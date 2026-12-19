-- POP Barber, client : aperçu en direct (natives), caméra, comparaison avant / après, achat, sauvegarde.
-- Sauvegarde : skinchanger (+ esx_skin) si présent, sinon illenium-appearance, sinon apparence appliquée seulement.

local CATS = {}
for _, c in ipairs(Config.Categories) do CATS[c.id] = c end
local open = nil         -- index du salon ouvert
local original = nil     -- apparence à l'ouverture
local chosen = {}        -- [cat] = { index, color, opacity }
local cam, camMode, zoom = nil, 'face', 0.0

local function readLook(ped)
    local look = { hair = { index = GetPedDrawableVariation(ped, 2), texture = GetPedTextureVariation(ped, 2), color = GetPedHairColor(ped), highlight = GetPedHairHighlightColor(ped) } }
    for _, c in ipairs(Config.Categories) do
        if c.kind == 'overlay' then
            local ok, value, _, color, _, opacity = GetPedHeadOverlayData(ped, c.overlay)
            look[c.id] = { index = (ok and value ~= 255) and value or -1, color = color or 0, opacity = math.floor(((opacity or 1.0) * 100) + 0.5) }
        end
    end
    return look
end

local function applyOne(ped, id, v)
    local c = CATS[id]
    if not c or not v then return end
    if c.kind == 'hair' then
        SetPedComponentVariation(ped, 2, v.index, v.texture or 0, 0)
        SetPedHairColor(ped, v.color or 0, v.highlight or v.color or 0)
    else
        if v.index < 0 then
            SetPedHeadOverlay(ped, c.overlay, 255, 0.0)
        else
            SetPedHeadOverlay(ped, c.overlay, v.index, (v.opacity or 100) / 100.0)
            if c.colors ~= 'none' then SetPedHeadOverlayColor(ped, c.overlay, c.colors == 'makeup' and 2 or 1, v.color or 0, v.color or 0) end
        end
    end
end

local function applyLook(look)
    local ped = PlayerPedId()
    for id, v in pairs(look) do applyOne(ped, id, v) end
end

------------------------------------------------------------------------
-- Caméra
------------------------------------------------------------------------
local function placeCam()
    local ped = PlayerPedId()
    local c = Config.Camera[camMode] or Config.Camera.face
    local dist = math.max(0.4, c.dist - zoom)
    local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, dist, c.z)
    local look = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, c.z)
    if not cam then
        cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, c.fov, false, 0)
        SetCamActive(cam, true)
        RenderScriptCams(true, true, 500, true, false)
    end
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamFov(cam, c.fov)
    PointCamAtCoord(cam, look.x, look.y, look.z)
end

local function stopCam()
    if not cam then return end
    RenderScriptCams(false, true, 500, true, false)
    DestroyCam(cam, false)
    cam = nil
end

------------------------------------------------------------------------
-- Ouverture
------------------------------------------------------------------------
local function rgb(r, g, b) return ('#%02x%02x%02x'):format(r or 0, g or 0, b or 0) end
local function palette(kind)
    local out = {}
    if kind == 'hair' then
        for i = 0, GetNumHairColors() - 1 do out[#out + 1] = rgb(GetPedHairRgbColor(i)) end
    elseif kind == 'makeup' then
        for i = 0, GetNumMakeupColors() - 1 do out[#out + 1] = rgb(GetPedMakeupRgbColor(i)) end
    end
    return out
end

local function close(restore)
    if not open then return end
    open = nil
    if restore and original then applyLook(original) end
    original, chosen = nil, {}
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    stopCam()
    FreezeEntityPosition(PlayerPedId(), false)
end

local function openShop(i)
    if open then return end
    local ped = PlayerPedId()
    open, chosen, camMode, zoom = i, {}, 'face', 0.0
    original = readLook(ped)
    local cats = {}
    for _, c in ipairs(Config.Categories) do
        local count = c.kind == 'hair' and GetNumberOfPedDrawableVariations(ped, 2) or GetPedHeadOverlayNum(c.overlay)
        cats[#cats + 1] = { id = c.id, label = L('cat_' .. c.id), count = count, price = c.price, overlay = c.kind == 'overlay',
            opacity = c.opacity == true, colors = palette(c.colors), current = original[c.id] }
    end
    FreezeEntityPosition(ped, true)
    TaskStandStill(ped, -1)
    placeCam()
    SendNUIMessage({ action = 'open', data = { shop = Config.Shops[i].label, cats = cats, locale = GetLocaleTable(),
        rtl = Locales[Config.Locale] and Locales[Config.Locale]._rtl == true } })
    SetNuiFocus(true, true)
end

-- Sauvegarde dans le système d'apparence du serveur.
local OVERLAY_KEYS = {
    beard = { 'beard_1', 'beard_2', 'beard_3' }, eyebrows = { 'eyebrows_1', 'eyebrows_2', 'eyebrows_3' },
    chest = { 'chest_1', 'chest_2', 'chest_3' }, makeup = { 'makeup_1', 'makeup_2', 'makeup_3' },
    lipstick = { 'lipstick_1', 'lipstick_2', 'lipstick_3' }, blush = { 'blush_1', 'blush_2', 'blush_3' },
}
local function persist()
    if GetResourceState('skinchanger') == 'started' then
        for id, v in pairs(chosen) do
            if id == 'hair' then
                TriggerEvent('skinchanger:change', 'hair_1', v.index)
                TriggerEvent('skinchanger:change', 'hair_2', v.texture or 0)
                TriggerEvent('skinchanger:change', 'hair_color_1', v.color or 0)
                TriggerEvent('skinchanger:change', 'hair_color_2', v.highlight or v.color or 0)
            elseif OVERLAY_KEYS[id] then
                local k = OVERLAY_KEYS[id]
                TriggerEvent('skinchanger:change', k[1], v.index < 0 and 0 or v.index)
                TriggerEvent('skinchanger:change', k[2], v.index < 0 and 0 or math.floor((v.opacity or 100) / 10))
                TriggerEvent('skinchanger:change', k[3], v.color or 0)
            end
        end
        TriggerEvent('skinchanger:getSkin', function(skin) TriggerServerEvent('esx_skin:save', skin) end)
        -- skinchanger réapplique tout le skin : on remet la tenue de l'inventaire POP.
        if GetResourceState('pop_inventory') == 'started' then pcall(function() exports.pop_inventory:RefreshEquipment() end) end
        return true
    end
    if GetResourceState('illenium-appearance') == 'started' then
        local ok = pcall(function()
            local app = exports['illenium-appearance']:getPedAppearance(PlayerPedId())
            TriggerServerEvent('illenium-appearance:server:saveAppearance', app)
        end)
        return ok
    end
    return false
end

------------------------------------------------------------------------
-- NUI
------------------------------------------------------------------------
RegisterNUICallback('preview', function(d, cb)
    cb('ok')
    if not open or type(d) ~= 'table' or not CATS[d.cat] then return end
    local base = chosen[d.cat] or original[d.cat] or {}
    local v = { index = math.floor(tonumber(d.index) or base.index or 0), color = math.floor(tonumber(d.color) or base.color or 0),
        opacity = math.max(0, math.min(100, math.floor(tonumber(d.opacity) or base.opacity or 100))), texture = 0 }
    if d.cat == 'hair' then v.highlight = v.color end
    chosen[d.cat] = v
    applyOne(PlayerPedId(), d.cat, v)
end)
RegisterNUICallback('drop', function(d, cb)
    cb('ok')
    if not open or not d or not CATS[d.cat] then return end
    chosen[d.cat] = nil
    applyOne(PlayerPedId(), d.cat, original[d.cat])
end)
RegisterNUICallback('compare', function(d, cb)
    cb('ok')
    if not open then return end
    applyLook(original)
    if not (d and d.before) then for id, v in pairs(chosen) do applyOne(PlayerPedId(), id, v) end end
end)
RegisterNUICallback('reset', function(_, cb) cb('ok') if open then chosen = {} applyLook(original) end end)
RegisterNUICallback('camera', function(d, cb)
    cb('ok')
    if not open then return end
    if d and Config.Camera[d.mode] then camMode, zoom = d.mode, 0.0 end
    if d and d.zoom then zoom = math.max(-0.6, math.min(0.4, zoom + (tonumber(d.zoom) or 0) * 0.1)) end
    if d and d.turn then
        local ped = PlayerPedId()
        SetEntityHeading(ped, GetEntityHeading(ped) + (tonumber(d.turn) or 0) * 12.0)
    end
    placeCam()
end)
RegisterNUICallback('buy', function(_, cb)
    cb('ok')
    if not open then return end
    local ids = {}
    for id in pairs(chosen) do ids[#ids + 1] = id end
    if #ids == 0 then return Bridge.Notify(L('nothing'), 'error') end
    local shop = open
    CreateThread(function()
        local ok, res = Callback.Await('pop_barber:buy', shop, ids)
        if not ok then return Bridge.Notify(L(res or 'error'), 'error') end
        local saved = persist()
        Bridge.Notify(L('paid', res), 'success')
        if not saved then Bridge.Notify(L('no_save'), 'inform') end
        original = readLook(PlayerPedId())
        close(false)
    end)
end)
RegisterNUICallback('close', function(_, cb) cb('ok') close(true) end)

CreateThread(function()
    while not Bridge.IsLoaded() do Wait(500) end
    for i, s in ipairs(Config.Shops) do
        if Config.Blip then
            local b = AddBlipForCoord(s.coords.x, s.coords.y, s.coords.z)
            SetBlipSprite(b, Config.Blip.sprite); SetBlipColour(b, Config.Blip.color); SetBlipScale(b, Config.Blip.scale)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING'); AddTextComponentSubstringPlayerName(s.label); EndTextCommandSetBlipName(b)
        end
        Bridge.Target.AddBoxZone('pop_barber_' .. i, s.coords, vec3(1.6, 1.6, 2.2), 0.0, {
            { label = L('open_shop'), icon = 'fa-solid fa-scissors', distance = 2.5, onSelect = function() openShop(i) end },
        })
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and open then close(true) end
end)
