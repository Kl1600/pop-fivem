-- pop_license : fonctions communes du serveur (table License).
-- Le serveur est seul juge : types, paiement, cooldowns et examens sont lus ici, jamais sur parole du client.

License = {
    Ids = {},       -- [src] = identifier (gardé pour les drops, où le framework peut déjà l'avoir oublié)
    Cache = {},     -- [identifier] = { [type] = { status, issuedAt, revokedAt } } (format §4.3)
    Busy = {},      -- [src] = 'theory' | licType : un seul examen à la fois
    Theory = {},    -- [src] = { token, ids, startedAt }
    Exams = {},     -- [src] = examen pratique (server/exam.lua)
    Cooldowns = {}, -- [identifier] = { [type] = os.time() de fin }
}

-- Types connus : le code ('theory') puis les permis de Config.Licenses.
License.Types = { 'theory' }
for licType in pairs(Config.Licenses) do License.Types[#License.Types + 1] = licType end
table.sort(License.Types, function(a, b)
    if a == 'theory' then return b ~= 'theory' end
    if b == 'theory' then return false end
    return a < b
end)

function License.Debug(msg, ...)
    if Config.Debug then print(('[pop_license] ' .. msg):format(...)) end
end

--- licType connu. allowTheory : accepte aussi 'theory' (exports).
function License.IsType(licType, allowTheory)
    if type(licType) ~= 'string' then return false end
    if licType == 'theory' then return allowTheory == true end
    return Config.Licenses[licType] ~= nil
end

--- Clé du framework pour un type ('esx' | 'qb'), nil = rien à écrire.
function License.FrameworkKey(licType, fw)
    local def = licType == 'theory' and Config.Theory or Config.Licenses[licType]
    return def and def[fw] or nil
end

function License.Notify(src, key, notifyType, ...)
    Bridge.Notify(src, L(key, ...), notifyType or 'info')
end

function License.FormatPrice(price)
    return ('%s%s'):format(Config.Currency or '', math.floor(tonumber(price) or 0))
end

--- Identifier d'un joueur chargé (nil sinon). Le premier appel le mémorise pour les drops.
function License.Identifier(src)
    if not Bridge.GetPlayer(src) then return nil end
    local id = Bridge.GetIdentifier(src)
    if id then License.Ids[src] = id end
    return id
end

--- Source en ligne d'un identifier (nil si hors ligne).
function License.SourceOf(identifier)
    for src, id in pairs(License.Ids) do
        if id == identifier then return src end
    end
    return nil
end

------------------------------------------------------------------------
-- Paiement (§10.3) : standalone gratuit ; sinon espèces, puis banque.
------------------------------------------------------------------------

--- true, account | false, 'not_enough_money'. account vaut nil si rien n'a été retiré.
function License.Pay(src, price)
    price = math.floor(tonumber(price) or 0)
    if price <= 0 or Bridge.Framework == 'standalone' then return true, nil end
    for _, account in ipairs({ 'cash', 'bank' }) do
        if Bridge.GetMoney(src, account) >= price and Bridge.RemoveMoney(src, account, price, 'pop_license') then
            License.Notify(src, 'paid', 'info', License.FormatPrice(price))
            return true, account
        end
    end
    return false, 'not_enough_money'
end

--- Remboursement sur le même compte, seulement si le serveur échoue à créer l'examen.
function License.Refund(src, account, price)
    if not account then return end
    Bridge.AddMoney(src, account, math.floor(tonumber(price) or 0), 'pop_license refund')
end

------------------------------------------------------------------------
-- Cooldowns (§10.2) : par identifier et par type, en mémoire.
------------------------------------------------------------------------

function License.SetCooldown(identifier, licType)
    if not identifier then return end
    local t = License.Cooldowns[identifier] or {}
    t[licType] = os.time() + math.floor((tonumber(Config.RetryDelay) or 0) * 60)
    License.Cooldowns[identifier] = t
end

--- Minutes restantes (arrondies au-dessus), nil si aucun cooldown.
function License.CooldownLeft(identifier, licType)
    local t = License.Cooldowns[identifier]
    local untilTime = t and t[licType]
    if not untilTime then return nil end
    local left = untilTime - os.time()
    if left <= 0 then
        t[licType] = nil
        return nil
    end
    return math.ceil(left / 60)
end

------------------------------------------------------------------------
-- Contrôles communs des examens (startTheory / startPractical)
------------------------------------------------------------------------

--- identifier | nil, err, args
function License.CheckSchool(src, licType)
    local id = License.Identifier(src)
    if not id then return nil, 'error' end
    if not Bridge.IsNear(src, Config.School.Ped.xyz, Config.UseDistance) then return nil, 'too_far' end
    if Bridge.IsDead(src) then return nil, 'error' end
    local lic = License.Get(id)[licType]
    if lic and lic.status == 'valid' then return nil, 'already_have' end
    if License.Busy[src] then return nil, 'exam_running' end
    local minutes = License.CooldownLeft(id, licType)
    if minutes then return nil, 'retry_wait', { minutes } end
    return id
end

------------------------------------------------------------------------
-- Logs (pop_logs facultatif)
------------------------------------------------------------------------

function License.Log(titleKey, src, fields)
    if GetResourceState('pop_logs') ~= 'started' then return end
    pcall(function() exports.pop_logs:SendPlayer('license', L(titleKey), src, fields or {}) end)
end

function License.LogField(key, value)
    return { name = L(key), value = tostring(value), inline = true }
end
