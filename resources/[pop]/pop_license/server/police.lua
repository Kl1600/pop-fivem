-- pop_license : contrôle et retrait des permis par la police, et sa propre carte.
-- Métier, grade et distance sont lus par le serveur ; le client ne fournit que l'ID de la cible.

--- Carte §4.4 : nom et permis seulement (aucun identifier).
function License.BuildCard(src, canRevoke, target)
    local identifier = License.Ids[src] or License.Identifier(src)
    return {
        name = Bridge.GetName(src) or GetPlayerName(src) or '?',
        licenses = License.Copy(License.Get(identifier)),
        canRevoke = canRevoke == true,
        target = target,
    }
end

-- Contrôles communs de inspect / revoke. Renvoie l'identifier de la cible, ou nil, err.
local function checkOfficer(src, target)
    if not License.Identifier(src) then return nil, 'error' end
    if not Bridge.HasJob(src, Config.Police.Jobs) then return nil, 'wrong_job' end
    if Bridge.Framework ~= 'standalone' then
        local job = Bridge.GetJob(src)
        if not job or not job.onDuty then return nil, 'wrong_job' end
    end
    target = tonumber(target)
    if not target or math.type(target) ~= 'integer' or target == src then return nil, 'error' end
    local identifier = License.Identifier(target)
    if not identifier then return nil, 'no_player_near' end
    local coords = Bridge.GetCoords(target)
    if not coords or not Bridge.IsNear(src, coords, Config.Police.Distance + 1.0) then return nil, 'too_far' end
    return identifier, target
end

Callback.Register('pop_license:inspect', function(src, target)
    local identifier, t = checkOfficer(src, target)
    if not identifier then return false, t end
    if not License.Cache[identifier] then License.Cache[identifier] = License.Load(identifier) end
    License.Log('log_inspect', src, { License.LogField('log_officer', Bridge.GetName(src) or GetPlayerName(src) or src) })
    return true, License.BuildCard(t, Bridge.HasJob(src, Config.Police.RevokeJobs), t)
end)

Callback.Register('pop_license:revoke', function(src, target, licType)
    local identifier, t = checkOfficer(src, target)
    if not identifier then return false, t end
    if not Bridge.HasJob(src, Config.Police.RevokeJobs) then return false, 'no_permission' end
    if not License.IsType(licType) then return false, 'error' end
    if not License.IsValid(identifier, licType) then return false, 'not_found' end
    if not License.Revoke(identifier, licType, src) then return false, 'error' end
    return true, License.BuildCard(t, true, t)
end)

Callback.Register('pop_license:showOwn', function(src)
    if not License.Identifier(src) then return false, 'error' end
    return true, License.BuildCard(src, false, nil)
end)
