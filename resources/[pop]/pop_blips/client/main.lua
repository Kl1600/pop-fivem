-- pop_blips : carte rangée. Les scripts POP déclarent leurs blips (Bridge.AddBlip),
-- pop_blips applique le style de la catégorie, remplit la légende et retire les doublons.
-- Aucun thread : tout se fait à l'appel des exports.

local entries = {}   -- clé -> { cat, coords, owner, handle }
local seq = 0
local hidden = {}
for _, c in ipairs(Config.Hidden or {}) do hidden[c] = true end

-- Légende de la grande carte : une entrée par catégorie (ids 12 et plus, libres dans le jeu).
local catIds = {}
for i, cat in ipairs(Config.Order) do
    local id = 11 + i
    catIds[cat] = id
    AddTextEntry('BLIP_CAT_' .. id, L('cat_' .. cat))
end

local function debug(...)
    if Config.Debug then print('[pop_blips]', ...) end
end

local function findDuplicate(cat, coords, radius)
    if not radius or radius <= 0 then return nil end
    for key, e in pairs(entries) do
        if e.cat == cat and #(e.coords - coords) <= radius then return key end
    end
    return nil
end

--- Ajoute un blip. Renvoie une clé (texte) à donner à remove, ou false si le blip est caché ou en double.
local function add(category, coords, label, style)
    local owner = GetInvokingResource() or GetCurrentResourceName()
    local cat = Config.Categories[category] and category or 'other'
    if hidden[cat] then return false end
    if type(coords) ~= 'vector3' then coords = vector3(coords.x + 0.0, coords.y + 0.0, coords.z + 0.0) end

    local def = Config.Categories[cat]
    local dup = findDuplicate(cat, coords, def.merge)
    if dup then
        debug(('doublon ignoré : %s %s (%s)'):format(cat, tostring(label), owner))
        return dup
    end

    style = style or {}
    local sprite = def.keepStyle and (style.sprite or def.sprite) or (def.sprite or style.sprite)
    local color  = def.keepStyle and (style.color or def.color) or (def.color or style.color)
    local scale  = def.scale or style.scale or Config.DefaultScale

    local b = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(b, sprite or 1)
    SetBlipColour(b, color or 0)
    SetBlipScale(b, scale + 0.0)
    SetBlipDisplay(b, 4)
    SetBlipAsShortRange(b, Config.ShortRange)
    SetBlipCategory(b, catIds[cat] or catIds.other)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label or L('cat_' .. cat))
    EndTextCommandSetBlipName(b)

    seq = seq + 1
    local key = ('%s:%d'):format(cat, seq)
    entries[key] = { cat = cat, coords = coords, owner = owner, handle = b }
    return key
end

local function remove(key)
    local e = entries[key]
    if not e then return end
    -- Seul le script qui a créé le blip peut le retirer.
    local owner = GetInvokingResource()
    if owner and owner ~= e.owner then return end
    if DoesBlipExist(e.handle) then RemoveBlip(e.handle) end
    entries[key] = nil
end

exports('add', add)
exports('remove', remove)

-- Un script s'arrête : ses blips partent avec lui.
AddEventHandler('onClientResourceStop', function(res)
    if res == GetCurrentResourceName() then
        for _, e in pairs(entries) do
            if DoesBlipExist(e.handle) then RemoveBlip(e.handle) end
        end
        entries = {}
        return
    end
    for key, e in pairs(entries) do
        if e.owner == res then
            if DoesBlipExist(e.handle) then RemoveBlip(e.handle) end
            entries[key] = nil
        end
    end
end)
