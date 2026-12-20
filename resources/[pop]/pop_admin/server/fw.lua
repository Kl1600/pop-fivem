-- pop_admin : seul point d'accès au framework pour les fichiers serveur de la v2.
-- À la migration au gabarit POP, FW.* sera remplacé par Bridge.* sans toucher au reste.
-- luacheck: globals FW

FW = {}

-- Objets framework, récupérés à la première utilisation (aucun coût au repos).
local core = {}

local function getCore(name)
    if core[name] then return core[name] end
    local obj
    if name == 'esx' and GetResourceState('es_extended') == 'started' then
        local ok, res = pcall(function() return exports['es_extended']:getSharedObject() end)
        obj = ok and res or nil
    elseif name == 'qb' and GetResourceState('qb-core') == 'started' then
        local ok, res = pcall(function() return exports['qb-core']:GetCoreObject() end)
        obj = ok and res or nil
    end
    core[name] = obj
    return obj
end

-- Nettoie un texte libre : caractères de contrôle et < > retirés, espaces de bord retirés,
-- coupé à `max` caractères (UTF-8 sûr).
function FW.Clean(s, max)
    if type(s) ~= 'string' and type(s) ~= 'number' then return '' end
    s = tostring(s):gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if max and (utf8.len(s) or #s) > max then
        local stop = utf8.offset(s, max + 1)
        s = stop and s:sub(1, stop - 1) or s:sub(1, max)
    end
    return s
end

-- Longueur en caractères (UTF-8), repli en octets si la chaîne est invalide.
function FW.Len(s)
    return utf8.len(s) or #s
end

-- Nom du personnage (framework) ; nil si inconnu.
function FW.Name(src)
    src = tonumber(src)
    if not src or src <= 0 then return nil end
    local name
    if GetResourceState('qbx_core') == 'started' then
        pcall(function()
            local p = exports.qbx_core:GetPlayer(src)
            local ci = p and p.PlayerData and p.PlayerData.charinfo
            if ci then name = ('%s %s'):format(ci.firstname or '', ci.lastname or '') end
        end)
    elseif getCore('esx') then
        pcall(function()
            local x = getCore('esx').GetPlayerFromId(src)
            if x and x.getName then name = x.getName() end
        end)
    elseif getCore('qb') then
        pcall(function()
            local p = getCore('qb').Functions.GetPlayer(src)
            local ci = p and p.PlayerData and p.PlayerData.charinfo
            if ci then name = ('%s %s'):format(ci.firstname or '', ci.lastname or '') end
        end)
    end
    name = FW.Clean(name, 80)
    return name ~= '' and name or nil
end

-- License Rockstar (identité v2 : sanctions, reports, téléportations).
function FW.License(src)
    src = tonumber(src)
    if not src or src <= 0 then return nil end
    local lic = GetPlayerIdentifierByType(tostring(src), 'license')
    if lic and lic ~= '' then return lic:lower() end
    for _, id in ipairs(GetPlayerIdentifiers(tostring(src)) or {}) do
        if id:sub(1, 8) == 'license:' or id:sub(1, 9) == 'license2:' then return id:lower() end
    end
    return nil
end

-- Nom FiveM (jamais nil).
function FW.PlayerName(src)
    local name = src and GetPlayerName(tostring(src))
    name = FW.Clean(name, 80)
    return name ~= '' and name or ('ID ' .. tostring(src))
end

-- Identifiant Discord numérique (sans préfixe) ou nil.
function FW.DiscordId(src)
    local id = GetPlayerIdentifierByType(tostring(src), 'discord')
    id = id and id:match('^discord:(%d+)$')
    return id
end

-- Tous les identifiants du joueur, en minuscules (pour les bans).
function FW.Identifiers(src)
    local out = {}
    for _, id in ipairs(GetPlayerIdentifiers(tostring(src)) or {}) do out[#out + 1] = id:lower() end
    return out
end

-- Vrai si l'ID serveur correspond à un joueur connecté.
function FW.Online(src)
    src = tonumber(src)
    return src ~= nil and src > 0 and GetPlayerName(tostring(src)) ~= nil
end

-- ID serveur du joueur connecté ayant cette license, ou nil.
function FW.FindByLicense(license)
    if not license then return nil end
    for _, p in ipairs(GetPlayers()) do
        local s = tonumber(p)
        if s and FW.License(s) == license then return s end
    end
    return nil
end
