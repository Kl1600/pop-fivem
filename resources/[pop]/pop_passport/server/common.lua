-- Fonctions communes du serveur pop_passport (chargé en premier, voir fxmanifest).
-- Passe par le bridge : fonctionne avec ESX, QBCore, Qbox et standalone.

Passport = {}

local ICON = 'fas fa-passport'
local FEMALE = GetHashKey('mp_f_freemode_01')

-- Génère un numéro de passeport : 1 lettre + 8 chiffres
local function genNumber(prefix)
    local n = ''
    for _ = 1, 8 do n = n .. tostring(math.random(0, 9)) end
    return prefix .. n
end

--- Sexe d'après le modèle du ped (freemode) : 'F' ou 'M'.
local function pedSex(src)
    local ped = GetPlayerPed(src)
    return (ped ~= 0 and GetEntityModel(ped) == FEMALE) and 'F' or 'M'
end

--- Skin (table ou JSON) -> 'F' / 'M', ou nil si illisible.
local function skinSex(skin)
    if type(skin) == 'string' then
        local ok, decoded = pcall(json.decode, skin)
        skin = ok and decoded or nil
    end
    if type(skin) ~= 'table' then return nil end
    return skin.sex == 1 and 'F' or 'M'
end

------------------------------------------------------------------------
-- Framework direct (isolé ici) : le bridge ne donne ni la date de naissance ni le sexe
-- du personnage. cb(firstname, lastname, sex, dob).
------------------------------------------------------------------------
function Passport.CharacterInfo(src, identifier, cb)
    local fw = Bridge.Framework
    if fw == 'esx' then
        -- ESX : table users (comme à l'origine).
        MySQL.query('SELECT firstname, lastname, skin, dateofbirth FROM users WHERE identifier = ?', {
            identifier
        }, function(result)
            local r = result and result[1]
            if not r then
                print('[pop_passport] Aucun user en DB pour:', identifier)
                return
            end
            cb(r.firstname, r.lastname, skinSex(r.skin or '{}') or 'M', r.dateofbirth)
        end)
    elseif fw == 'qbcore' or fw == 'qbox' then
        -- QBCore / Qbox : PlayerData.charinfo (gender 1 = femme).
        local p = Bridge.GetPlayer(src)
        local ci = (p and p.PlayerData and p.PlayerData.charinfo) or {}
        cb(ci.firstname, ci.lastname, tonumber(ci.gender) == 1 and 'F' or 'M', ci.birthdate)
    else
        -- Standalone : nom du bridge, sexe d'après le ped, pas de date de naissance.
        local full = Bridge.GetName(src) or ''
        local first, last = full:match('^(%S+)%s+(.+)$')
        cb(first or (full ~= '' and full or nil), last, pedSex(src), nil)
    end
end

--- Métadonnées d'un passeport (type 'us' | 'mx') et nom de l'objet.
function Passport.BuildMetadata(src, passportType, firstname, lastname, sex, dob)
    local isMx = (passportType == 'mx')
    -- Validité : Config.ValidityYears (10 ans)
    local today  = os.date('%Y-%m-%d')
    local expiry = os.date('%Y-%m-%d', os.time() + (Config.ValidityYears * 365 * 24 * 3600))
    return {
        firstname   = firstname or L('unknown'),
        lastname    = lastname or L('unknown'),
        sex         = sex or 'M',
        dob         = dob,
        identifier  = Bridge.GetIdentifier(src),
        number      = genNumber(isMx and 'G' or 'A'),
        nationality = isMx and 'MEXICANA' or 'USA',
        authority   = isMx and 'SRE CHIHUAHUA' or 'DOS SAN ANDREAS',
        pob         = isMx and 'MEXICO' or 'SAN ANDREAS',
        issueDate   = today,
        expiryDate  = expiry,
        type        = passportType,
        description = L('passport_description', isMx and 'MX' or 'US', firstname or '?', lastname or '?')
    }, isMx and 'passport_mx' or 'passport_us'
end

--- Donne l'objet. Avec pop_inventory : dépôt possible dans un conteneur (portefeuille),
--- sans contrôle de poids comme à l'origine ; sinon inventaire détecté par le bridge.
local function givePassport(src, item, metadata, containerId)
    if GetResourceState('pop_inventory') == 'started' then
        if containerId then
            exports['pop_inventory']:addItemToContainer(src, containerId, item, 1, metadata)
        else
            exports['pop_inventory']:GiveItem(src, item, 1, metadata)
        end
        return true
    end
    return Bridge.AddItem(src, item, 1, metadata)
end

-- type : 'us' | 'mx'
function Passport.Issue(targetId, passportType, containerId, customData)
    passportType = (passportType == 'mx') and 'mx' or 'us'
    local src = tonumber(targetId)
    if not src or not Bridge.GetPlayer(src) then
        return
    end

    local function proceed(firstname, lastname, sex, dob)
        local metadata, item = Passport.BuildMetadata(src, passportType, firstname, lastname, sex, dob)
        if givePassport(src, item, metadata, containerId) then
            Bridge.Notify(src, { icon = ICON, message = L('passport_received'), duration = Config.NotifyReceived })
        else
            Bridge.Notify(src, { icon = ICON, message = L('inventory_full'), duration = Config.NotifyReceived })
        end
    end

    if customData then
        proceed(customData.firstname, customData.lastname, skinSex(customData.skin or '{}') or 'M', customData.dob)
    else
        Passport.CharacterInfo(src, Bridge.GetIdentifier(src), proceed)
    end
end

--- Source du joueur connecté qui a cet identifiant, ou nil.
function Passport.FindSource(identifier)
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if Bridge.GetIdentifier(src) == identifier then return src end
    end
    return nil
end
