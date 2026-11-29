-- pop_impound, client : options d'interaction sur une entité et sous-menus.
-- Un sous-menu remplace les options de l'entité (ox_target, qb-target et prompt, sans toucher au bridge).

Menu = {}

local menus = {} -- [key] = { id, entity, options, base, sub, token, onClose }

local function apply(m, entity, options)
    if m.id then Bridge.Target.Remove(m.id) end
    m.id, m.entity, m.options = nil, entity, options
    if entity and DoesEntityExist(entity) then
        m.id = Bridge.Target.AddLocalEntity(entity, options)
    end
end

--- onSelect lancé dans son propre thread (les callbacks attendent le serveur).
function Menu.Async(fn)
    return function(entity)
        CreateThread(function() fn(entity) end)
    end
end

--- Options de base d'une entité (remplace tout, sous-menu compris).
function Menu.Set(key, entity, options)
    local m = menus[key]
    if not m then
        m = {}
        menus[key] = m
    end
    m.sub, m.base, m.baseEntity, m.onClose = false, nil, nil, nil
    m.token = (m.token or 0) + 1
    apply(m, entity, options)
end

--- Sous-menu : mémorise les options de base, les remplace, et y revient après timeoutMs.
--- onClose (facultatif) est appelé quand on revient aux options de base.
function Menu.Sub(key, entity, options, timeoutMs, onClose)
    local m = menus[key]
    if not m then
        m = {}
        menus[key] = m
    end
    if not m.sub then
        m.base, m.baseEntity = m.options, m.entity
        m.sub = true
    end
    if onClose then m.onClose = onClose end
    m.token = (m.token or 0) + 1
    apply(m, entity, options)

    local token = m.token
    SetTimeout(timeoutMs or 15000, function()
        if menus[key] == m and m.token == token then Menu.Close(key) end
    end)
end

--- Retour aux options de base.
function Menu.Close(key)
    local m = menus[key]
    if not m or not m.sub then return end
    local onClose = m.onClose
    m.sub, m.onClose = false, nil
    m.token = (m.token or 0) + 1
    if m.base then
        apply(m, m.baseEntity, m.base)
    elseif m.id then
        Bridge.Target.Remove(m.id)
        m.id = nil
    end
    m.base, m.baseEntity = nil, nil
    if onClose then onClose() end
end

--- Retire toutes les options de la clé.
function Menu.Clear(key)
    local m = menus[key]
    if not m then return end
    local onClose = m.sub and m.onClose or nil
    menus[key] = nil
    m.token = (m.token or 0) + 1
    if m.id then Bridge.Target.Remove(m.id) end
    if onClose then onClose() end
end

function Menu.IsSub(key)
    local m = menus[key]
    return m ~= nil and m.sub == true
end

function Menu.Entity(key)
    local m = menus[key]
    return m and m.entity or nil
end

--- Option « Annuler » qui termine chaque sous-menu.
function Menu.CancelOption(key, distance)
    return {
        label = L('cancel'),
        icon = 'fas fa-xmark',
        distance = distance,
        onSelect = function() Menu.Close(key) end,
    }
end

--- Sous-menu des motifs (Config.Reasons) : onPick(reasonId) dans un thread.
function Menu.Reasons(key, distance, onPick)
    local options = {}
    for _, id in ipairs(Config.Reasons) do
        options[#options + 1] = {
            label = L('reason_' .. id),
            icon = 'fas fa-file-pen',
            distance = distance,
            onSelect = Menu.Async(function()
                Menu.Close(key)
                onPick(id)
            end),
        }
    end
    options[#options + 1] = Menu.CancelOption(key, distance)
    return options
end
