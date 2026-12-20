-- pop_license : synchronisation des permis avec le framework (framework direct, chaque appel sous pcall).
-- ESX : table user_licenses (types de esx_dmvschool). QBCore / Qbox : metadata.licences.
-- Notre table pop_license_licenses fait foi ; le framework n'est qu'un miroir.

local FW = Bridge.Framework
local IS_QB = FW == 'qbcore' or FW == 'qbox'

local function fwKey(licType)
    if FW == 'esx' then return License.FrameworkKey(licType, 'esx') end
    if IS_QB then return License.FrameworkKey(licType, 'qb') end
    return nil
end

local function safe(label, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then print(('[pop_license] framework %s failed: %s'):format(label, tostring(err))) end
    return ok
end

------------------------------------------------------------------------
-- QBCore / Qbox : metadata.licences (framework direct)
------------------------------------------------------------------------

local function qbPlayer(src)
    if FW == 'qbox' then return exports.qbx_core:GetPlayer(src) end
    return Bridge.GetPlayer(src)
end

local function qbSet(src, key, value)
    local player = qbPlayer(src)
    if not player then return end
    local t = {}
    for k, v in pairs(player.PlayerData.metadata.licences or {}) do t[k] = v end
    if t[key] == value then return end
    t[key] = value
    player.Functions.SetMetaData('licences', t)
end

------------------------------------------------------------------------
-- ESX : user_licenses (owner = identifier ESX)
------------------------------------------------------------------------

local function esxGive(src, identifier, key)
    if GetResourceState('esx_license') == 'started' and src then
        TriggerEvent('esx_license:addLicense', src, key, function() end)
        return
    end
    MySQL.insert.await([[INSERT INTO `user_licenses` (`type`, `owner`) SELECT ?, ? FROM DUAL
        WHERE NOT EXISTS (SELECT 1 FROM `user_licenses` WHERE `type` = ? AND `owner` = ?)]], { key, identifier, key, identifier })
end

local function esxRemove(identifier, key)
    MySQL.update.await('DELETE FROM `user_licenses` WHERE `type` = ? AND `owner` = ?', { key, identifier })
end

------------------------------------------------------------------------
-- API utilisée par server/database.lua
------------------------------------------------------------------------

function License.FrameworkGive(src, identifier, licType)
    local key = fwKey(licType)
    if not key then return end
    if FW == 'esx' then
        safe('give', esxGive, src, identifier, key)
    elseif IS_QB and src then
        safe('give', qbSet, src, key, true)
    end
end

--- src nil = joueur hors ligne : ESX en SQL ; QB / Qbox au prochain chargement (import).
function License.FrameworkRemove(src, identifier, licType)
    local key = fwKey(licType)
    if not key then return end
    if FW == 'esx' then
        safe('remove', esxRemove, identifier, key)
    elseif IS_QB and src then
        safe('remove', qbSet, src, key, false)
    end
end

--- Clés présentes dans le framework pour ce joueur : { [key] = true }.
local function readKeys(src, identifier)
    local present = {}
    if FW == 'esx' then
        local rows = MySQL.query.await('SELECT `type` FROM `user_licenses` WHERE `owner` = ?', { identifier }) or {}
        for _, r in ipairs(rows) do present[r.type] = true end
    elseif IS_QB then
        local player = qbPlayer(src)
        for k, v in pairs(player and player.PlayerData.metadata.licences or {}) do
            if v == true then present[k] = true end
        end
    end
    return present
end

--- Import au chargement : aucune perte pour un serveur qui avait esx_dmvschool ou des permis QB.
--- Présent dans le framework et absent chez nous → ajouté (valid). Retiré chez nous et présent → retiré du framework.
function License.FrameworkImport(src, identifier)
    if FW ~= 'esx' and not IS_QB then return end
    local ok, present = pcall(readKeys, src, identifier)
    if not ok then
        print(('[pop_license] framework read failed: %s'):format(tostring(present)))
        return
    end
    local cache = License.Cache[identifier] or {}
    for _, licType in ipairs(License.Types) do
        local key = fwKey(licType)
        if key and present[key] then
            local lic = cache[licType]
            if not lic and IS_QB and not Config.ImportQB then
                -- QB / Qbox donnent `driver = true` à tout nouveau personnage : pas d'import par défaut.
                License.Debug('skip qb import %s for %s', licType, identifier)
            elseif not lic then
                safe('import', License.Store, identifier, licType)
                License.Debug('imported %s for %s', licType, identifier)
            elseif lic.status == 'revoked' then
                License.FrameworkRemove(src, identifier, licType)
            end
        end
    end
end
