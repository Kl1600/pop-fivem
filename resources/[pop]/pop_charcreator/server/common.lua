-- Fonctions communes du serveur pop_charcreator (chargé en premier, voir fxmanifest).
-- Appels ESX directs (table users, cache xPlayer) regroupés en bas de ce fichier.

CharCreator = {}

-- Sécurité : un personnage déjà créé ne peut pas être réécrit par le client.
-- adminReopen[src] = true uniquement si un admin a ouvert le créateur (/charcreator).
CharCreator.adminReopen = {}
CharCreator.saving = {}
CharCreator.inCreatorInstance = {}

-- Contrôle du skin envoyé par le client : modèle freemode seulement et valeurs
-- dans les limites normales de skinchanger. Renvoie false si quelque chose cloche.
local FREEMODE = { [0] = GetHashKey('mp_m_freemode_01'), [1] = GetHashKey('mp_f_freemode_01') }
local FREEMODE_NAMES = { mp_m_freemode_01 = 0, mp_f_freemode_01 = 1 }

function CharCreator.isValidSkin(src, skin)
    local sex = tonumber(skin.sex)
    if sex ~= 0 and sex ~= 1 then return false end

    -- Champ « model » éventuel : seulement les deux modèles freemode, cohérent avec sex
    if skin.model ~= nil and FREEMODE_NAMES[skin.model] ~= sex then return false end

    -- Ped réel du joueur (vu par le serveur) : doit être le freemode du bon sexe
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then
        local model = GetEntityModel(ped)
        if model ~= FREEMODE[0] and model ~= FREEMODE[1] then return false end
    end

    local count = 0
    for k, v in pairs(skin) do
        count = count + 1
        if count > 150 or type(k) ~= 'string' or #k > 32 then return false end
        if k ~= 'model' then
            local n = tonumber(v)
            if not n or n ~= n then return false end -- nombre obligatoire (pas de table, pas de NaN)
            if k == 'height' then
                if n < 80 or n > 120 then return false end
            elseif n < -1 or n > 1000 then
                return false
            end
        end
    end
    return true
end

-- Tenue choisie (numéros de vêtements) : mêmes limites que le skin.
function CharCreator.isValidClothes(clothes)
    if clothes == nil then return true end
    local count = 0
    for k, v in pairs(clothes) do
        count = count + 1
        local n = tonumber(v)
        if count > 60 or type(k) ~= 'string' or not n or n ~= n or n < -1 or n > 1000 then return false end
    end
    return true
end

function CharCreator.cleanText(value, maxLen)
    if type(value) ~= 'string' then return nil end
    value = value:gsub('[%c<>]', ''):match('^%s*(.-)%s*$')
    if value == '' then return nil end
    return value:sub(1, maxLen)
end

------------------------------------------------------------------------
-- Framework direct (ESX) : le Bridge n'a pas d'équivalent pour ce qui suit.
--  * prénom / identité / skin stockés dans la table `users` (schéma ESX) ;
--  * cache mémoire xPlayer.set / setName, pour que les autres scripts (HUD, carte d'identité…)
--    voient le nouveau nom tout de suite.
-- Hors ESX, le personnage est géré par le framework : le créateur ne s'ouvre pas tout seul et
-- n'enregistre rien (aucune requête sur `users`, aucun kit donné).
------------------------------------------------------------------------
local esxObject = nil

local function getESX()
    if Bridge.Framework ~= 'esx' then return nil end
    if not esxObject then
        local ok, obj = pcall(function() return exports['es_extended']:getSharedObject() end)
        if ok then esxObject = obj end
    end
    return esxObject
end

function CharCreator.isESX()
    return getESX() ~= nil
end

-- Prénom en base (ESX) ; nil / '' = personnage pas encore créé. Async : cb(firstname).
function CharCreator.fetchFirstname(identifier, cb)
    if not CharCreator.isESX() or not identifier then return end
    MySQL.scalar('SELECT firstname FROM users WHERE identifier = ?', { identifier }, cb)
end

-- Même chose en attente (dans un thread). Renvoie found, firstname (found = false hors ESX).
function CharCreator.awaitFirstname(identifier)
    if not CharCreator.isESX() or not identifier then return false end
    local row = MySQL.single.await('SELECT firstname FROM users WHERE identifier = ?', { identifier })
    return true, row and row.firstname
end

-- Identité : cache mémoire ESX + sauvegarde (skin, nom, date de naissance, sexe, taille).
function CharCreator.saveIdentity(src, identifier, skin, fn, ln, dob, sex, height)
    local esx = getESX()
    local xPlayer = esx and esx.GetPlayerFromId(src)
    if not xPlayer then return end

    -- Instantly update ESX Memory Cache so other scripts (like HUDs) see the new name
    xPlayer.set('firstName', fn)
    xPlayer.set('lastName', ln)

    local fullName = string.format('%s %s', fn, ln)
    if xPlayer.setName then
        xPlayer.setName(fullName)
    end
    -- Some older ESX versions use these exact string cases:
    xPlayer.set('firstname', fn)
    xPlayer.set('lastname', ln)
    xPlayer.set('dateofbirth', dob)
    xPlayer.set('sex', sex)
    xPlayer.set('height', height)

    -- Asynchronously save skin, name and identity (dateofbirth/sex/height)
    MySQL.update('UPDATE users SET skin = ?, firstname = ?, lastname = ?, dateofbirth = ?, sex = ?, height = ? WHERE identifier = ?', {
        json.encode(skin), fn, ln, dob, sex, height, identifier
    })
end
