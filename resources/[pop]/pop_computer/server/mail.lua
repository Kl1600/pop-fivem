-- Mail : messagerie interne entre personnages (adresses de pop_computer_profiles).
-- L'expéditeur est toujours l'adresse du profil de la session, jamais une valeur du client.
-- luacheck: globals Computer

local DB = Computer.DB
local Limits = Computer.Limits

local PAGE = 30
local MAX_ID = 4294967295
local SEARCH_MAX = 8
local LABEL_MAX = 40
local SYSTEM_PER_SECOND = 5

local lastSend = {} -- [identifier] = os.time() du dernier envoi

Computer.Mail = {}

local function mailOut(r, withBody)
    local m = {
        id = r.id, from = r.sender, from_label = r.sender_label, to = r.recipient,
        subject = r.subject, sent_at = r.sent_at,
    }
    if withBody then m.body = r.body else m.read = r.read_at ~= nil end
    return m
end

--- Adresse normalisée (minuscules, sans blancs), ou nil si invalide.
local function normAddress(v)
    if type(v) ~= 'string' or #v > 64 then return nil end
    v = Computer.Trim(v):lower()
    if v == '' or not v:match('^[a-z0-9._%-]+@[a-z0-9.%-]+$') then return nil end
    return v
end

--- Prévient le destinataire s'il est en ligne (ordinateur ouvert ou non : le client décide).
local function push(recipientAddress, id, from, fromLabel, subject)
    local profile = DB.GetProfileByAddress(recipientAddress)
    local rsrc = profile and Computer.FindSource(profile.owner)
    if not rsrc then return end
    TriggerClientEvent('pop_computer:client:mail', rsrc, {
        id = id, from = from, from_label = fromLabel, subject = subject,
        unread = DB.CountUnread(recipientAddress),
    })
end

--- Insère un mail et prévient le destinataire. system = true : mail sans boîte d'envoi (noreply).
--- Renvoie l'id ou nil.
function Computer.Mail.Deliver(from, fromLabel, to, subject, body, system)
    local id = DB.InsertMail(from, fromLabel, to, subject, body, os.time(), system)
    if not id then return nil end
    push(to, id, from, fromLabel, subject)
    return id
end

--- Valide objet + corps. Renvoie subject, body ou nil + err + arg.
function Computer.Mail.Validate(subject, body)
    local s, err, arg = Computer.Text(subject, { max = Limits.mailSubject })
    if not s then return nil, err, arg end
    local b
    b, err, arg = Computer.Text(body, { max = Limits.mailBody, multiline = true })
    if not b then return nil, err, arg end
    -- NOTE: un mail vide (ni objet ni texte) est refusé ; l'objet seul est accepté (« (sans objet) » côté NUI).
    if s == '' and b == '' then return nil, 'error' end
    return s, b
end

------------------------------------------------------------------------
-- Callbacks
------------------------------------------------------------------------

Computer.SessionCallback('pop_computer:mail:list', function(_, s, data)
    if type(data) ~= 'table' or (data.folder ~= 'inbox' and data.folder ~= 'sent') then return Computer.Fail('error') end
    local before = MAX_ID
    if data.before ~= nil then
        before = Computer.Id(data.before)
        if not before then return Computer.Fail('error') end
    end
    local rows = data.folder == 'inbox' and DB.ListInbox(s.address, before, PAGE + 1) or DB.ListSent(s.address, before, PAGE + 1)
    local items = {}
    for i = 1, math.min(#rows, PAGE) do
        local m = mailOut(rows[i], false)
        if data.folder == 'sent' then m.read = true end
        items[i] = m
    end
    return { ok = true, items = items, unread = DB.CountUnread(s.address), more = #rows > PAGE }
end)

Computer.SessionCallback('pop_computer:mail:get', function(_, s, data)
    local id = type(data) == 'table' and Computer.Id(data.id)
    if not id then return Computer.Fail('error') end
    local r = DB.GetMail(s.address, id)
    if not r then return Computer.Fail('error') end
    if r.recipient == s.address and r.read_at == nil then DB.MarkRead(s.address, id, os.time()) end
    return { ok = true, mail = mailOut(r, true), unread = DB.CountUnread(s.address) }
end)

Computer.SessionCallback('pop_computer:mail:send', function(src, s, data)
    if type(data) ~= 'table' then return Computer.Fail('error') end
    local to = normAddress(data.to)
    if not to then return Computer.Fail('mail_unknown_address') end
    if to == s.address then return Computer.Fail('mail_self') end
    local subject, body, arg = Computer.Mail.Validate(data.subject, data.body)
    if not subject then return Computer.Fail(body, arg) end

    -- Délai entre deux envois, par personnage (posé avant toute attente SQL).
    local now = os.time()
    local last = lastSend[s.identifier]
    if last and now - last < Limits.mailCooldown then
        return Computer.Fail('cooldown', Limits.mailCooldown - (now - last))
    end
    lastSend[s.identifier] = now

    if not DB.AddressExists(to) then
        lastSend[s.identifier] = last
        return Computer.Fail('mail_unknown_address')
    end
    local label = Computer.Cut(s.name or '', LABEL_MAX)
    local id = Computer.Mail.Deliver(s.address, label, to, subject, body, false)
    if not id then
        lastSend[s.identifier] = last
        return Computer.Fail('error')
    end
    Computer.Log('mail #%d %s -> %s (src %s)', id, s.address, to, src)
    return { ok = true, id = id }
end)

Computer.SessionCallback('pop_computer:mail:delete', function(_, s, data)
    local id = type(data) == 'table' and Computer.Id(data.id)
    if not id then return Computer.Fail('error') end
    if not DB.DeleteMail(s.address, id) then return Computer.Fail('error') end
    return { ok = true }
end)

Computer.SessionCallback('pop_computer:mail:search', function(_, s, data)
    if type(data) ~= 'table' or type(data.q) ~= 'string' or #data.q > 64 then return Computer.Fail('error') end
    local q = Computer.Trim(data.q):lower()
    if #q < 2 then return { ok = true, items = {} } end
    if not q:match('^[a-z0-9._@%-]+$') then return { ok = true, items = {} } end
    local prefix = q:gsub('[!%%_]', '!%0')
    local items = {}
    for i, r in ipairs(DB.SearchAddresses(prefix, s.address, SEARCH_MAX)) do items[i] = r.address end
    return { ok = true, items = items }
end)

------------------------------------------------------------------------
-- Mail système (export SendMail)
------------------------------------------------------------------------

--- to = source joueur ou adresse ; mail = { from_label, subject, body }. Renvoie true si envoyé.
function Computer.Mail.System(to, mail, resource)
    resource = resource or '?'
    if not Computer.Ready or type(mail) ~= 'table' then return false end
    if not Computer.Rate('res:' .. resource, 'sendMail', SYSTEM_PER_SECOND) then
        Computer.Log('SendMail rate limit for resource %s', resource)
        return false
    end
    local address
    if type(to) == 'number' then
        local identifier = Bridge.GetIdentifier(to)
        local profile = identifier and Computer.EnsureProfile(to, identifier)
        address = profile and profile.address
    else
        address = normAddress(to)
        if address and not DB.AddressExists(address) then address = nil end
    end
    if not address then return false end

    local label, err = Computer.Text(mail.from_label, { max = LABEL_MAX })
    if not label or err then return false end
    local subject, body = Computer.Mail.Validate(mail.subject, mail.body)
    if not subject then return false end
    local id = Computer.Mail.Deliver('noreply@' .. Config.Mail.Domain, label ~= '' and label or nil, address, subject, body, true)
    Computer.Log('system mail #%s from %s -> %s', tostring(id), resource, address)
    return id ~= nil
end
