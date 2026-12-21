-- pop_iceskate: Christmas market around the rink. The Olentrix props (olentrix_mpc_market) are
-- placed from its pop_layout.json around Config.Market.anchor. Local, frozen objects created
-- only near the market and deleted when leaving; a 1 s distance check otherwise.
-- (Marché de Noël : objets posés autour de la patinoire, seulement à proximité.)

local cfg = Config.Market
local layout, spawned = nil, {}
local skip = {}

local function loadLayout()
    if layout then return layout end
    if GetResourceState(cfg.resource) ~= 'started' then return nil end
    local raw = LoadResourceFile(cfg.resource, 'pop_layout.json')
    layout = raw and json.decode(raw) or nil
    if not layout and Config.Debug then print('^3[pop_iceskate] market layout not found^7') end
    return layout
end

local function ground(a)
    local ok, z = GetGroundZFor_3dCoord(a.x, a.y, a.z + 2.0, false)
    return ok and z or a.z - 1.0
end

-- The parking under the market: parked-car generators off, cars cleared, props hidden.
local cleared = false

local function clearParking(on)
    local a, r = cfg.anchor, cfg.clearRadius or 50.0
    local x1, y1, x2, y2 = a.x - r, a.y - r, a.x + r, a.y + r
    if on then
        SetAllVehicleGeneratorsActiveInArea(x1, y1, a.z - 10.0, x2, y2, a.z + 10.0, false, false)
        RemoveVehiclesFromGeneratorsInArea(x1, y1, a.z - 10.0, x2, y2, a.z + 10.0, 0)
        ClearAreaOfVehicles(a.x, a.y, a.z, r, false, false, false, false, false, false)
        for _, m in ipairs(cfg.hide or {}) do
            CreateModelHideExcludingScriptObjects(a.x, a.y, a.z, r, joaat(m), true)
        end
    elseif cleared then
        SetAllVehicleGeneratorsActiveInArea(x1, y1, a.z - 10.0, x2, y2, a.z + 10.0, true, false)
        for _, m in ipairs(cfg.hide or {}) do
            RemoveModelHide(a.x, a.y, a.z, r, joaat(m), false)
        end
    end
    cleared = on
end

local function despawn()
    for _, obj in ipairs(spawned) do
        if DoesEntityExist(obj) then DeleteEntity(obj) end
    end
    spawned = {}
    clearParking(false)
end

local function spawn()
    local list = loadLayout()
    if not list then return false end
    for _, m in ipairs(cfg.skip or {}) do skip[m] = true end
    local a = cfg.anchor
    local base = ground(a)
    local models = {}
    clearParking(true)
    -- Custom ground first: the props then stand on it.
    local g = cfg.ground
    if g and IsModelInCdimage(joaat(g.model)) then
        local hash = joaat(g.model)
        RequestModel(hash)
        local t = GetGameTimer() + 8000
        while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
        if HasModelLoaded(hash) then
            local p = Config.MarketPoint(g.x, g.y, 0.0, 0.0)
            local obj = CreateObjectNoOffset(hash, p.x, p.y, base, false, false, false)
            if obj ~= 0 then
                SetEntityHeading(obj, p.w)
                FreezeEntityPosition(obj, true)
                SetEntityCollision(obj, false, false)
                spawned[#spawned + 1] = obj
                base = base + (g.lift or 0.03)
            end
            SetModelAsNoLongerNeeded(hash)
        end
    end
    for _, e in ipairs(list) do
        if not skip[e.m] and e.x * e.x + e.y * e.y <= cfg.radius * cfg.radius then
            local hash = joaat(e.m)
            if not models[hash] then
                models[hash] = IsModelInCdimage(hash)
                if models[hash] then RequestModel(hash) end
            end
        end
    end
    local timeout = GetGameTimer() + 8000
    for hash, ok in pairs(models) do
        while ok and not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(10) end
    end
    for _, e in ipairs(list) do
        local hash = joaat(e.m)
        if models[hash] and HasModelLoaded(hash) and not skip[e.m] then
            local p = Config.MarketPoint(e.x, e.y, 0.0, e.h)
            local obj = CreateObjectNoOffset(hash, p.x, p.y, base + e.z, false, false, false)
            if obj ~= 0 then
                SetEntityHeading(obj, p.w)
                FreezeEntityPosition(obj, true)
                spawned[#spawned + 1] = obj
            end
        end
    end
    for hash in pairs(models) do SetModelAsNoLongerNeeded(hash) end
    if Config.Debug then print(('[pop_iceskate] market: %d props placed'):format(#spawned)) end
    return true
end

--- Re-place the market (tuning command, after moving the anchor).
function Ice.RespawnMarket()
    despawn()
    if not cfg.enabled then return end
    if #(GetEntityCoords(PlayerPedId()) - cfg.anchor.xyz) < cfg.spawnDistance then spawn() end
end

if cfg and cfg.enabled then
    CreateThread(function()
        while true do
            local d = #(GetEntityCoords(PlayerPedId()) - cfg.anchor.xyz)
            if #spawned == 0 and d < cfg.spawnDistance then
                if not spawn() then Wait(4000) end
            elseif #spawned > 0 and d > cfg.spawnDistance + 50.0 then
                despawn()
            end
            Wait(1000)
        end
    end)
end

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then despawn() end
end)
