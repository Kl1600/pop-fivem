-- Fichiers, Éditeur, Notes, Réglages. Toute requête filtre par propriétaire (WHERE id = ? AND owner = ?).
-- luacheck: globals Computer

local DB = Computer.DB
local Limits = Computer.Limits

local KINDS = {
    doc  = { body = Limits.docBody,  max = Limits.docsMax },
    note = { body = Limits.noteBody, max = Limits.notesMax },
}

--- Échappe un texte pour LIKE ... ESCAPE '!' et l'entoure de %.
function Computer.LikeContains(q)
    return '%' .. q:gsub('[!%%_]', '!%0') .. '%'
end

local function docOut(r)
    return {
        id = r.id, kind = r.kind, title = r.title, body = r.body,
        pinned = r.pinned == 1 or r.pinned == true, updated_at = r.updated_at,
    }
end

Computer.SessionCallback('pop_computer:docs:list', function(_, s, data)
    if type(data) ~= 'table' or not KINDS[data.kind] then return Computer.Fail('error') end
    local pattern
    if data.q ~= nil then
        local q, err, arg = Computer.Text(data.q, { max = Limits.title })
        if not q then return Computer.Fail(err, arg) end
        if q ~= '' then pattern = Computer.LikeContains(q) end
    end
    local rows = DB.ListDocs(s.identifier, data.kind, pattern, KINDS[data.kind].max)
    if not rows then return Computer.Fail('error') end
    local items = {}
    for i, r in ipairs(rows) do
        items[i] = {
            id = r.id, title = r.title, pinned = r.pinned == 1 or r.pinned == true,
            updated_at = r.updated_at, preview = r.preview or '',
        }
    end
    return { ok = true, items = items }
end)

Computer.SessionCallback('pop_computer:docs:get', function(_, s, data)
    local id = type(data) == 'table' and Computer.Id(data.id)
    if not id then return Computer.Fail('error') end
    local r = DB.GetDoc(s.identifier, id)
    if not r then return Computer.Fail('error') end
    return { ok = true, doc = docOut(r) }
end)

Computer.SessionCallback('pop_computer:docs:save', function(_, s, data)
    if type(data) ~= 'table' or not KINDS[data.kind] then return Computer.Fail('error') end
    local kind = KINDS[data.kind]
    local id = nil
    if data.id ~= nil then
        id = Computer.Id(data.id)
        if not id then return Computer.Fail('error') end
    end
    if data.pinned ~= nil and type(data.pinned) ~= 'boolean' then return Computer.Fail('error') end

    -- Notes : titre = première ligne coupée à 60 par le serveur. Documents : titre trop long refusé.
    local title, err, arg = Computer.Text(data.title, { max = Limits.title, required = true, cut = data.kind == 'note' })
    if not title then return Computer.Fail(err, arg) end
    local body
    body, err, arg = Computer.Text(data.body, { max = kind.body, multiline = true })
    if not body then return Computer.Fail(err, arg) end

    local now = os.time()
    if id then
        if DB.UpdateDoc(s.identifier, id, data.kind, title, body, data.pinned, now) < 1 then return Computer.Fail('error') end
        return { ok = true, id = id, updated_at = now }
    end

    local lockKey = 'docs:' .. s.identifier
    if not Computer.Lock(lockKey) then return Computer.Fail('busy') end
    local count = DB.CountDocs(s.identifier, data.kind)
    if count >= kind.max then
        Computer.Unlock(lockKey)
        return Computer.Fail('limit_reached', kind.max)
    end
    local newId = DB.InsertDoc(s.identifier, data.kind, title, body, data.pinned == true, now)
    Computer.Unlock(lockKey)
    if not newId then return Computer.Fail('error') end
    return { ok = true, id = newId, updated_at = now }
end)

Computer.SessionCallback('pop_computer:docs:delete', function(_, s, data)
    local id = type(data) == 'table' and Computer.Id(data.id)
    if not id then return Computer.Fail('error') end
    if DB.DeleteDoc(s.identifier, id) < 1 then return Computer.Fail('error') end
    return { ok = true }
end)

Computer.SessionCallback('pop_computer:settings:set', function(_, s, data)
    if type(data) ~= 'table' or not Computer.IsWallpaper(data.wallpaper) then return Computer.Fail('error') end
    if not DB.SetWallpaper(s.identifier, data.wallpaper) then return Computer.Fail('error') end
    s.wallpaper = data.wallpaper
    return { ok = true }
end)
