-- pop_license : table pop_license_licenses (source de vérité) et cache par identifier.

local CREATE = [[
CREATE TABLE IF NOT EXISTS `pop_license_licenses` (
    `id`         INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `identifier` VARCHAR(64)  NOT NULL,
    `type`       VARCHAR(16)  NOT NULL,
    `status`     VARCHAR(8)   NOT NULL DEFAULT 'valid',
    `issued_at`  INT UNSIGNED NOT NULL,
    `revoked_at` INT UNSIGNED NULL DEFAULT NULL,
    `revoked_by` VARCHAR(64)  NULL DEFAULT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uniq_identifier_type` (`identifier`, `type`)
)]]

local ready = promise.new()

CreateThread(function()
    local ok, err = pcall(MySQL.query.await, CREATE)
    if not ok then print(('[pop_license] CREATE TABLE failed: %s'):format(tostring(err))) end
    ready:resolve(true)
end)

local function awaitReady()
    Citizen.Await(ready) -- rend la main tout de suite une fois la table créée
end

local function copy(list)
    local out = {}
    for k, v in pairs(list or {}) do
        out[k] = { status = v.status, issuedAt = v.issuedAt, revokedAt = v.revokedAt }
    end
    return out
end
License.Copy = copy

--- Lecture SQL directe (format §4.3).
function License.Load(identifier)
    awaitReady()
    local rows = MySQL.query.await('SELECT `type`, `status`, `issued_at`, `revoked_at` FROM `pop_license_licenses` WHERE `identifier` = ?', { identifier }) or {}
    local out = {}
    for _, r in ipairs(rows) do
        out[r.type] = { status = r.status, issuedAt = tonumber(r.issued_at), revokedAt = tonumber(r.revoked_at) }
    end
    return out
end

--- Permis d'un identifier : cache si le joueur est en ligne, sinon requête directe.
function License.Get(identifier)
    if not identifier then return {} end
    return License.Cache[identifier] or License.Load(identifier)
end

--- true si le type est valide pour cet identifier.
function License.IsValid(identifier, licType)
    local lic = License.Get(identifier)[licType]
    return lic ~= nil and lic.status == 'valid'
end

local function pushClient(identifier)
    local src = License.SourceOf(identifier)
    if src then TriggerClientEvent('pop_license:client:refresh', src, copy(License.Cache[identifier])) end
end
License.PushClient = pushClient

--- Insère ou réactive un permis en base (sans framework ni event). Renvoie l'horodatage.
function License.Store(identifier, licType)
    local now = os.time()
    MySQL.insert.await([[INSERT INTO `pop_license_licenses` (`identifier`, `type`, `status`, `issued_at`) VALUES (?, ?, 'valid', ?)
        ON DUPLICATE KEY UPDATE `status` = 'valid', `issued_at` = VALUES(`issued_at`), `revoked_at` = NULL, `revoked_by` = NULL]],
        { identifier, licType, now })
    local cache = License.Cache[identifier]
    if cache then cache[licType] = { status = 'valid', issuedAt = now } end
    return now
end

--- Donne un permis à un joueur en ligne. Seuls la correction serveur, la boucle d'examen et les exports l'appellent.
function License.Grant(src, licType)
    if not License.IsType(licType, true) then return false end
    local identifier = License.Identifier(src)
    if not identifier then return false end
    local ok, err = pcall(License.Store, identifier, licType)
    if not ok then
        print(('[pop_license] grant failed: %s'):format(tostring(err)))
        return false
    end
    if License.Cooldowns[identifier] then License.Cooldowns[identifier][licType] = nil end
    License.FrameworkGive(src, identifier, licType)
    pushClient(identifier)
    TriggerEvent('pop_license:server:granted', src, licType)
    License.Log('log_granted', src, { License.LogField('log_type', L('lic_' .. licType)) })
    return true
end

--- Retire un permis (en ligne ou hors ligne). bySrc : agent (nom enregistré), nil pour un export.
function License.Revoke(identifier, licType, bySrc)
    if not identifier or not License.IsType(licType, true) then return false end
    local now = os.time()
    local officer = bySrc and Bridge.GetName(bySrc) or nil
    if officer then officer = officer:sub(1, 64) end
    local ok, affected = pcall(MySQL.update.await, [[UPDATE `pop_license_licenses` SET `status` = 'revoked', `revoked_at` = ?, `revoked_by` = ?
        WHERE `identifier` = ? AND `type` = ? AND `status` = 'valid']], { now, officer, identifier, licType })
    if not ok or (tonumber(affected) or 0) < 1 then return false end

    local cache = License.Cache[identifier]
    if cache and cache[licType] then
        cache[licType].status, cache[licType].revokedAt = 'revoked', now
    end
    License.SetCooldown(identifier, licType)
    local src = License.SourceOf(identifier)
    License.FrameworkRemove(src, identifier, licType)
    if src then
        License.Notify(src, 'revoked_you', 'error', L('lic_' .. licType))
        pushClient(identifier)
    end
    TriggerEvent('pop_license:server:revoked', identifier, licType, bySrc)
    local fields = { License.LogField('log_type', L('lic_' .. licType)) }
    if officer then fields[#fields + 1] = License.LogField('log_officer', officer) end
    License.Log('log_revoked', src or bySrc, fields)
    return true
end

------------------------------------------------------------------------
-- Chargement / déchargement des joueurs
------------------------------------------------------------------------

Bridge.OnPlayerLoaded(function(src)
    local identifier = License.Identifier(src)
    if not identifier then return end
    local ok, list = pcall(License.Load, identifier)
    if not ok then
        print(('[pop_license] load failed: %s'):format(tostring(list)))
        list = {}
    end
    License.Cache[identifier] = list
    License.FrameworkImport(src, identifier)
    pushClient(identifier)
end)

local function unload(src)
    local identifier = License.Ids[src]
    if License.ExamDropped then License.ExamDropped(src) end
    License.Theory[src], License.Busy[src], License.Ids[src] = nil, nil, nil
    if identifier and not License.SourceOf(identifier) then License.Cache[identifier] = nil end
end

Bridge.OnPlayerUnloaded(unload)
Bridge.OnPlayerDropped(unload)

Callback.Register('pop_license:getMine', function(src)
    local identifier = License.Identifier(src)
    if not identifier then return {} end
    if not License.Cache[identifier] then License.Cache[identifier] = License.Load(identifier) end
    return copy(License.Cache[identifier])
end)
