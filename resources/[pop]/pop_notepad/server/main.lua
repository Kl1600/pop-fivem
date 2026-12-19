-- POP Notepad, serveur : il ouvre l'interface sur utilisation d'un objet, puis valide
-- tout ce que le client renvoie (objet possédé, longueurs, papier, délai).

local open = {}      -- [src] = 'notepad' | 'printer' : ce que le serveur a ouvert pour ce joueur
local lastWrite = {} -- [src] = os.time()

local function clean(str, max)
    if type(str) ~= 'string' then return '' end
    str = str:gsub('[%z\1-\8\11\12\14-\31]', '')  -- caractères de contrôle (on garde les retours à la ligne)
    str = str:gsub('^%s+', ''):gsub('%s+$', '')
    if #str > max then str = str:sub(1, max) end
    return str
end

-- Métadonnée d'un document reçue de l'inventaire (ou d'un autre script) : jamais de confiance.
local function readable(meta)
    meta = type(meta) == 'table' and meta or {}
    local official = meta.kind == 'official'
    return {
        title  = clean(meta.title, 80),
        text   = clean(meta.text, official and Config.MaxOfficialText or Config.MaxText),
        author = clean(meta.author, 60),
        date   = clean(meta.date, 20),
        kind   = official and 'official' or (meta.kind == 'printer' and 'printer' or 'notepad'),
        mono   = meta.mono == true,
    }
end

local function use(src, item, itemData)
    src = tonumber(src)
    if not src or src <= 0 then return end
    if item == Config.Items.notepad or item == 'notepad' then
        open[src] = 'notepad'
        TriggerClientEvent('pop_notepad:client:open', src, { mode = 'notepad' })
    elseif item == Config.Items.printer or item == 'printer' then
        open[src] = 'printer'
        TriggerClientEvent('pop_notepad:client:open', src, {
            mode = 'printer', paper = Bridge.GetItemCount(src, Config.Items.paper), maxCopies = Config.MaxCopies,
        })
    elseif item == Config.Items.document or item == 'print_document' then
        local meta = type(itemData) == 'table' and (itemData.metadata or itemData.meta or itemData.info) or nil
        TriggerClientEvent('pop_notepad:client:read', src, readable(meta))
    end
end

-- Document remis par un autre script serveur (ex. contrat de travail de pop_management).
-- doc = { title, text, author?, mono? } ; renvoie true si l'objet a été donné.
exports('GiveDocument', function(src, doc)
    src = tonumber(src)
    if not src or type(doc) ~= 'table' then return false end
    local text = clean(doc.text, Config.MaxOfficialText)
    if text == '' then return false end
    local title = clean(doc.title, 80)
    return Bridge.AddItem(src, Config.Items.document, 1, {
        title = title ~= '' and title or nil,
        text = text,
        author = clean(doc.author, 60) ~= '' and clean(doc.author, 60) or Bridge.GetName(src),
        date = os.date('%d/%m/%Y'),
        kind = 'official',
        mono = doc.mono == true or nil,
        description = title ~= '' and title or nil,
    }) == true
end)

-- pop_inventory appelle cet événement depuis l'onUse de ses objets (serveur → serveur, jamais réseau).
AddEventHandler('pop_notepad:server:use', use)
exports('Use', use)

-- Autres inventaires (ox, qb, ESX…) : objets utilisables par le bridge.
CreateThread(function()
    if Bridge.Inventory == 'pop_inventory' then return end -- ses objets appellent déjà pop_notepad:server:use
    for key, item in pairs(Config.Items) do
        if key ~= 'paper' then
            Bridge.RegisterUsableItem(item, function(source, _, metadata)
                use(source, item, { metadata = metadata })
            end)
        end
    end
end)

Callback.Register('pop_notepad:write', function(src, data)
    local mode = open[src]
    if not mode or type(data) ~= 'table' then return false, 'error' end

    local now = os.time()
    if lastWrite[src] and now - lastWrite[src] < Config.Cooldown then
        return false, 'cooldown', Config.Cooldown - (now - lastWrite[src])
    end

    local title = clean(data.title, Config.MaxTitle)
    local text = clean(data.text, Config.MaxText)
    if text == '' then return false, 'empty_text' end

    local copies = 1
    if mode == 'notepad' then
        if not Bridge.HasItem(src, Config.Items.notepad) then return false, 'missing_item', L('item_notepad') end
    else
        if not Bridge.HasItem(src, Config.Items.printer) then return false, 'missing_item', L('item_printer') end
        copies = math.floor(tonumber(data.copies) or 1)
        if copies < 1 or copies > Config.MaxCopies then return false, 'error' end
        if Bridge.GetItemCount(src, Config.Items.paper) < copies then return false, 'not_enough_paper' end
    end

    local meta = {
        title = title ~= '' and title or nil,
        text = text,
        author = Bridge.GetName(src),
        date = os.date('%d/%m/%Y'),
        kind = mode,
        description = title ~= '' and title or text:sub(1, 40),
    }
    if not Bridge.CanCarry(src, Config.Items.document, copies) then return false, 'inventory_full' end
    if mode == 'printer' and not Bridge.RemoveItem(src, Config.Items.paper, copies) then return false, 'not_enough_paper' end
    if not Bridge.AddItem(src, Config.Items.document, copies, meta) then
        if mode == 'printer' then Bridge.AddItem(src, Config.Items.paper, copies) end -- on rend le papier
        return false, 'inventory_full'
    end

    lastWrite[src] = now
    open[src] = nil
    return true, mode == 'printer' and 'printed' or 'torn', copies
end)

RegisterNetEvent('pop_notepad:server:closed', function()
    open[source] = nil
end)

AddEventHandler('playerDropped', function()
    open[source] = nil
    lastWrite[source] = nil
end)
