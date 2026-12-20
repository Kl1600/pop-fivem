-- Navigateur : Annuaire (statut ouvert/fermé) et Petites annonces.
-- luacheck: globals Computer

local DB = Computer.DB
local Limits = Computer.Limits

local DIRECTORY_CACHE = 30 -- secondes
local ADS_PAGE = 50

------------------------------------------------------------------------
-- Annuaire : statut calculé à la demande, mis en cache 30 s (aucune minuterie).
------------------------------------------------------------------------

local dirCache = { at = -DIRECTORY_CACHE, open = {} }

local function directoryStatus()
    local now = os.time()
    if now - dirCache.at < DIRECTORY_CACHE then return dirCache.open end
    -- Jobs ayant au moins un employé connecté et en service.
    local onDuty = {}
    for _, src in ipairs(Bridge.GetPlayers()) do
        local job = Bridge.GetJob(src)
        if job and job.name and job.onDuty then onDuty[job.name] = true end
    end
    local open = {}
    for i, d in ipairs(Config.Directory) do
        open[i] = d.job ~= nil and onDuty[d.job] == true
    end
    dirCache.at, dirCache.open = now, open
    return open
end

Computer.SessionCallback('pop_computer:web:directory', function()
    return { ok = true, open = directoryStatus() }
end)

------------------------------------------------------------------------
-- Petites annonces
------------------------------------------------------------------------

Computer.SessionCallback('pop_computer:ads:list', function(_, s, data)
    local category = nil
    if type(data) == 'table' and data.category ~= nil then
        if not Computer.CategorySet[data.category] then return Computer.Fail('error') end
        category = data.category
    end
    local rows = DB.ListAds(category, os.time(), ADS_PAGE)
    local items = {}
    for i, r in ipairs(rows) do
        -- owner (identifiant du personnage) n'est jamais envoyé : seulement mine.
        items[i] = {
            id = r.id, category = r.category, title = r.title, body = r.body, price = r.price,
            author = r.author, created_at = r.created_at, expires_at = r.expires_at,
            mine = r.owner == s.identifier,
        }
    end
    return { ok = true, items = items }
end)

Computer.SessionCallback('pop_computer:ads:create', function(src, s, data)
    if type(data) ~= 'table' or not Computer.CategorySet[data.category] then return Computer.Fail('error') end
    local title, err, arg = Computer.Text(data.title, { max = Limits.adTitle, required = true })
    if not title then return Computer.Fail(err, arg) end
    local body
    body, err, arg = Computer.Text(data.body, { max = Limits.adBody, multiline = true, required = true, requiredErr = 'error' })
    if not body then return Computer.Fail(err, arg) end
    local price = nil
    if data.price ~= nil then
        price = Computer.Int(data.price, 0, Limits.adPriceMax)
        if not price then return Computer.Fail('error') end
    end

    local lockKey = 'ads:' .. s.identifier
    if not Computer.Lock(lockKey) then return Computer.Fail('busy') end
    local ok, res = pcall(function()
        local now = os.time()
        local max = Config.Ads.MaxPerPlayer
        if DB.CountActiveAds(s.identifier, now) >= max then return Computer.Fail('limit_reached', max) end

        -- Coût lu dans la config, jamais fourni par le client ; prélevé AVANT l'insertion.
        local cost = math.tointeger(Config.Ads.Price) or 0
        if cost > 0 and not Bridge.RemoveMoney(src, 'bank', cost, 'pop_computer_ad') then
            return Computer.Fail('not_enough_money')
        end
        local expires = now + math.max(1, tonumber(Config.Ads.DurationDays) or 7) * 86400
        local id = DB.InsertAd(s.identifier, s.address, data.category, title, body, price, now, expires)
        if not id then
            if cost > 0 then Bridge.AddMoney(src, 'bank', cost, 'pop_computer_ad_refund') end
            return Computer.Fail('error')
        end
        Computer.Log('ad #%d by %s (%s), cost %d', id, src, s.identifier, cost)
        return { ok = true, id = id }
    end)
    Computer.Unlock(lockKey)
    if not ok then
        print(('[%s] ads:create error: %s'):format(GetCurrentResourceName(), tostring(res)))
        return Computer.Fail('error')
    end
    return res
end)

Computer.SessionCallback('pop_computer:ads:delete', function(src, s, data)
    local id = type(data) == 'table' and Computer.Id(data.id)
    if not id then return Computer.Fail('error') end
    local owner = DB.GetAdOwner(id)
    if not owner then return Computer.Fail('error') end
    local isAdmin = owner ~= s.identifier and Bridge.IsAdmin(src)
    if owner ~= s.identifier and not isAdmin then return Computer.Fail('no_permission') end
    if DB.DeleteAd(id) < 1 then return Computer.Fail('error') end
    if isAdmin then Computer.Log('ad #%d deleted by admin %s (%s)', id, src, s.identifier) end
    return { ok = true }
end)
