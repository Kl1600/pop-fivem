-- pop_license : exports serveur (pop_police, application Police de POP Tab, concessions, MDT...).
-- srcOrIdentifier : source d'un joueur en ligne (number) ou identifier (string, joueur hors ligne possible).

local function resolve(srcOrIdentifier)
    if type(srcOrIdentifier) == 'string' and srcOrIdentifier ~= '' then
        local asNumber = tonumber(srcOrIdentifier)
        if asNumber and GetPlayerName(asNumber) then return License.Ids[asNumber] or License.Identifier(asNumber) end
        return srcOrIdentifier
    end
    local src = tonumber(srcOrIdentifier)
    if not src then return nil end
    return License.Ids[src] or License.Identifier(src)
end

--- Permis valide (bool).
exports('HasLicense', function(srcOrIdentifier, licType)
    if not License.IsType(licType, true) then return false end
    local identifier = resolve(srcOrIdentifier)
    if not identifier then return false end
    return License.IsValid(identifier, licType)
end)

--- Liste des permis (format §4.3), {} si inconnu.
exports('GetLicenses', function(srcOrIdentifier)
    local identifier = resolve(srcOrIdentifier)
    if not identifier then return {} end
    return License.Copy(License.Get(identifier))
end)

--- Donne un permis à un joueur en ligne (admin, script tiers).
exports('GrantLicense', function(src, licType)
    src = tonumber(src)
    if not src or not License.IsType(licType, true) then return false end
    return License.Grant(src, licType)
end)

--- Retire un permis (tribunal, MDT). bySrc facultatif : nom de l'agent enregistré.
exports('RevokeLicense', function(srcOrIdentifier, licType, bySrc)
    if not License.IsType(licType, true) then return false end
    local identifier = resolve(srcOrIdentifier)
    if not identifier then return false end
    return License.Revoke(identifier, licType, tonumber(bySrc))
end)
