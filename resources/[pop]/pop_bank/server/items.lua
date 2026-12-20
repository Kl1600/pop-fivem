-- Objets avec métadonnées (chéquiers, chèques, carte) : adaptateur pop_inventory (id d'objet)
-- et adaptateur générique Bridge (slot). La référence ref est opaque pour le client :
-- 'pop:<id>' ou 'slot:<n>', et toujours revérifiée ici contre l'inventaire du joueur.

Bank.Items = {}

local function usePop() return GetResourceState('pop_inventory') == 'started' end

--- Objets portés de ce nom : { { ref, name, meta, id | slot }, ... }.
function Bank.Items.List(src, name)
    local out = {}
    if usePop() then
        local ok, list = pcall(function() return exports.pop_inventory:GetPlayerItems(src, name) end)
        for _, it in ipairs(ok and type(list) == 'table' and list or {}) do
            if it.id ~= nil and it.defId == name then
                out[#out + 1] = { ref = 'pop:' .. tostring(it.id), name = name, meta = type(it.meta) == 'table' and it.meta or {}, id = it.id }
            end
        end
    elseif Bridge.SupportsMetadata() then
        for _, s in ipairs(Bridge.GetItems(src, name)) do
            if s.slot then
                out[#out + 1] = { ref = 'slot:' .. s.slot, name = name, meta = s.metadata or {}, slot = s.slot }
            end
        end
    end
    return out
end

--- Objet porté de ce nom avec cette référence, ou nil.
function Bank.Items.Find(src, name, ref)
    if type(ref) ~= 'string' or #ref > 80 then return nil end
    if not (ref:match('^pop:.+$') or ref:match('^slot:%d+$')) then return nil end
    for _, it in ipairs(Bank.Items.List(src, name)) do
        if it.ref == ref then return it end
    end
    return nil
end

function Bank.Items.Remove(src, found)
    if found.id ~= nil then
        local ok, res = pcall(function() return exports.pop_inventory:removeItemById(src, found.id) end)
        return ok and res ~= false
    end
    return Bridge.RemoveItem(src, found.name, 1, nil, found.slot)
end

--- Remplace les métadonnées. Sans pop_inventory : retrait puis remise avec la nouvelle meta
--- (l'ancien objet est rendu si la remise échoue).
function Bank.Items.SetMeta(src, found, meta)
    if found.id ~= nil then
        local ok, res = pcall(function() return exports.pop_inventory:UpdateItemMetadata(src, found.id, meta) end)
        return ok and res == true
    end
    if not Bridge.RemoveItem(src, found.name, 1, nil, found.slot) then return false end
    if Bridge.AddItem(src, found.name, 1, meta) then return true end
    Bridge.AddItem(src, found.name, 1, found.meta)
    return false
end

function Bank.Items.Give(src, name, meta)
    if usePop() then
        local ok, res = pcall(function() return exports.pop_inventory:addItem(src, name, 1, meta) end)
        return ok and res == true
    end
    return Bridge.AddItem(src, name, 1, meta)
end

function Bank.Items.CanCarry(src, name)
    return Bridge.CanCarry(src, name, 1)
end

------------------------------------------------------------------------
-- Chéquier hors pop_inventory : objet utilisable enregistré par le bridge.
-- Avec pop_inventory, l'objet déclenche déjà pop_inventory:openNUIcheck (client).
------------------------------------------------------------------------

-- Infos affichées sur la NUI chèque, ou nil, err.
function Bank.ChequeInfo(src, ref)
    if not Bank.ChequeWriteEnabled() then return nil, 'cheques_disabled' end
    local found = Bank.Items.Find(src, 'checkbook', ref) or Bank.Items.Find(src, 'checkbook_company', ref)
    if not found then return nil, 'checkbook_missing' end
    local issued = math.floor(tonumber(found.meta.chequesIssued) or 0)
    return {
        holder = Bridge.GetName(src) or '',
        companyLabel = found.name == 'checkbook_company' and (found.meta.companyLabel or found.meta.company) or nil,
        remaining = math.max(0, Config.Cheques.PerCheckbook - issued),
        currency = Config.Currency,
    }
end

-- Même valeur pour les clés simples des deux métadonnées (identifie la pile utilisée).
local function sameMeta(a, b)
    for k, v in pairs(b or {}) do
        if type(v) ~= 'table' and a[k] ~= v then return false end
    end
    return true
end

local function onUseCheckbook(name)
    return function(src, _, metadata)
        if not Bank.Ready then return end
        local found
        for _, it in ipairs(Bank.Items.List(src, name)) do
            if sameMeta(it.meta, metadata) then
                found = it
                break
            end
        end
        if not found then return end
        local info, err = Bank.ChequeInfo(src, found.ref)
        if not info then return Bank.Notify(src, L(err), 'error') end
        TriggerClientEvent('pop_bank:client:openCheque', src, found.ref, info)
    end
end

CreateThread(function()
    if usePop() or not Bank.ChequesEnabled() then return end
    Bridge.RegisterUsableItem('checkbook', onUseCheckbook('checkbook'))
    Bridge.RegisterUsableItem('checkbook_company', onUseCheckbook('checkbook_company'))
end)
