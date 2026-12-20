-- pop_admin : logs Discord (embeds) par catégorie.
-- Webhooks lus dans des convars serveur (`set`, jamais `setr`/`sets`), relues à chaque envoi.
-- Jamais d'URL en console ni envoyée au client, jamais d'IP ni d'identifiants bruts dans un embed.
-- Aucun thread : la file programme son envoi avec SetTimeout seulement quand elle n'est pas vide.
-- luacheck: globals Discord FW Need Staff

Discord = {}

local CATEGORIES = { 'sanctions', 'money', 'items', 'roles', 'reports', 'connections' }
local KNOWN = {}
for _, c in ipairs(CATEGORIES) do KNOWN[c] = true end

-- Libellés affichés (clés discord_cat_*).
local CAT_LABEL = {
    sanctions = 'Sanctions', money = 'Argent', items = 'Items',
    roles = 'Rôles', reports = 'Reports', connections = 'Connexions',
}

-- Couleurs existantes uniquement (#e74c3c, #3ddc84, #5695C8, blanc).
local COLORS = {
    sanctions = 0xE74C3C, money = 0x3DDC84, items = 0x5695C8,
    roles = 0x5695C8, reports = 0x5695C8, connections = 0xFFFFFF,
}

local PREFIXES = { 'https://discord.com/api/webhooks/', 'https://discordapp.com/api/webhooks/' }
local MAX_QUEUE = 100      -- embeds en attente par webhook
local SEND_GAP = 2000      -- ms minimum entre deux messages d'un même webhook
local MAX_TOTAL = 6000     -- caractères maximum par message (limite Discord)

local function validUrl(url)
    if type(url) ~= 'string' then return false end
    for _, p in ipairs(PREFIXES) do
        if url:sub(1, #p) == p then return true end
    end
    return false
end

-- URL du webhook d'une catégorie (convar propre, sinon secours), ou nil.
local function webhook(category)
    local url = GetConvar('pop_admin_webhook_' .. category, '')
    if validUrl(url) then return url end
    url = GetConvar('pop_admin_webhook', '')
    if validUrl(url) then return url end
    return nil
end

local function ulen(s) return utf8.len(s) or #s end

-- Coupe à `max` caractères en ajoutant « … » (UTF-8 sûr).
local function cut(s, max)
    s = tostring(s or '')
    if ulen(s) <= max then return s end
    local stop = utf8.offset(s, max)
    if not stop then return s:sub(1, max - 1) .. '…' end
    return s:sub(1, stop - 1) .. '…'
end

local function embedSize(e)
    local n = ulen(e.title or '') + ulen(e.description or '') + ulen(e.footer.text)
    for _, f in ipairs(e.fields) do n = n + ulen(f.name) + ulen(f.value) end
    return n
end

-- Construit un embed conforme aux limites Discord.
local function buildEmbed(category, title, fields, description)
    local e = {
        title = cut(title ~= nil and tostring(title) or CAT_LABEL[category], 256),
        color = COLORS[category],
        fields = {},
        footer = { text = 'pop_admin' },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    }
    if description ~= nil and tostring(description) ~= '' then e.description = cut(description, 4096) end
    if type(fields) == 'table' then
        for _, f in ipairs(fields) do
            if #e.fields >= 25 then break end
            if type(f) == 'table' then
                local name = f.name or f[1]
                local value = f.value or f[2]
                name = (name ~= nil and tostring(name) ~= '') and cut(name, 256) or '\u{200B}'
                value = (value ~= nil and tostring(value) ~= '') and cut(value, 1024) or '\u{200B}'
                e.fields[#e.fields + 1] = { name = name, value = value, inline = (f.inline or f[3]) == true }
            end
        end
    end
    -- Un embed seul ne doit pas dépasser la limite totale : on raccourcit la description, puis les champs.
    local size = embedSize(e)
    if size > MAX_TOTAL and e.description then
        local keep = ulen(e.description) - (size - MAX_TOTAL) - 1
        e.description = keep > 0 and cut(e.description, keep) or nil
        size = embedSize(e)
    end
    while size > MAX_TOTAL and #e.fields > 0 do
        table.remove(e.fields)
        size = embedSize(e)
    end
    return e, size
end

------------------------------------------------------------------------
-- File d'attente par webhook
------------------------------------------------------------------------
local queues = {}   -- [url] = { items = { { embed, size, cat } }, scheduled, nextAt }

local flush

local function schedule(url, q, delay)
    if q.scheduled then return end
    q.scheduled = true
    SetTimeout(math.max(delay, 50), function() flush(url) end)
end

local function post(url, body, cats, retried)
    local sep = url:find('?', 1, true) and '&' or '?'
    PerformHttpRequest(url .. sep .. 'wait=false', function(code, resBody)
        code = tonumber(code) or 0
        if code >= 200 and code < 300 then return end
        if code == 429 and not retried then
            local ok, data = pcall(json.decode, resBody or '')
            local wait = (ok and type(data) == 'table' and tonumber(data.retry_after)) or 2
            local q = queues[url]
            if q then q.nextAt = GetGameTimer() + math.floor(wait * 1000) + 250 end
            SetTimeout(math.floor(wait * 1000) + 250, function() post(url, body, cats, true) end)
            return
        end
        -- Jamais l'URL : seulement la ou les catégories et le code HTTP.
        print(('[pop_admin] Discord (%s) : échec HTTP %d'):format(cats, code))
    end, 'POST', body, { ['Content-Type'] = 'application/json' })
end

flush = function(url)
    local q = queues[url]
    if not q then return end
    q.scheduled = false
    if #q.items == 0 then return end
    local now = GetGameTimer()
    if q.nextAt and now < q.nextAt then
        schedule(url, q, q.nextAt - now)
        return
    end

    local batch, total, catSet, catList = {}, 0, {}, {}
    while #q.items > 0 and #batch < 10 do
        local item = q.items[1]
        if #batch > 0 and total + item.size > MAX_TOTAL then break end
        table.remove(q.items, 1)
        batch[#batch + 1] = item.embed
        total = total + item.size
        if not catSet[item.cat] then catSet[item.cat] = true catList[#catList + 1] = item.cat end
    end

    -- allowed_mentions ajouté à la main : garantit un tableau JSON vide (pas d'@everyone possible).
    local body = json.encode({ username = 'pop_admin', embeds = batch })
    body = body:sub(1, -2) .. ',"allowed_mentions":{"parse":[]}}'
    post(url, body, table.concat(catList, ', '))

    q.nextAt = now + SEND_GAP
    -- La file (vide) reste en mémoire pour garder l'écart de 2 s entre deux messages.
    if #q.items > 0 then schedule(url, q, SEND_GAP) end
end

-- Met en file un embed. Retourne true si la catégorie est configurée.
function Discord.Log(category, title, fields, description)
    if not KNOWN[category] then return false end
    local url = webhook(category)
    if not url then return false end
    local embed, size = buildEmbed(category, title, fields, description)
    local q = queues[url]
    if not q then
        q = { items = {}, scheduled = false }
        queues[url] = q
    end
    q.items[#q.items + 1] = { embed = embed, size = size, cat = category }
    while #q.items > MAX_QUEUE do table.remove(q.items, 1) end
    -- Petit délai : les événements simultanés partent dans le même message.
    schedule(url, q, 500)
    return true
end

-- État des 6 catégories (jamais l'URL).
function Discord.Status()
    local out = {}
    for _, c in ipairs(CATEGORIES) do out[#out + 1] = { key = c, configured = webhook(c) ~= nil } end
    return out
end

-- « Nom (ID 3)\nlicense:... » ; console : « Console ».
function Discord.Who(src)
    src = tonumber(src)
    if not src or src <= 0 then return 'Console' end
    return ('%s (ID %d)\n%s'):format(FW.PlayerName(src), src, FW.License(src) or '?')
end

-- Identifiants affichables : ID, license et mention Discord (jamais d'IP).
function Discord.Ids(src)
    src = tonumber(src)
    if not src or src <= 0 then return 'Console' end
    local out = ('ID %d\n%s'):format(src, FW.License(src) or '?')
    local did = FW.DiscordId(src)
    if did then out = out .. '\n<@' .. did .. '>' end
    return out
end

-- Libellé d'une catégorie (pour les notifications).
function Discord.Label(category)
    return CAT_LABEL[category] or tostring(category)
end

------------------------------------------------------------------------
-- Écran « Outils > Logs Discord »
------------------------------------------------------------------------
RegisterNetEvent('pop_admin:discord:request', function()
    local src = source
    if not Need(src, 'logs.discord') then return end
    TriggerClientEvent('pop_admin:discord:status', src, Discord.Status())
end)

RegisterNetEvent('pop_admin:discord:test', function(category)
    local src = source
    if not Need(src, 'logs.discord') then return end
    if type(category) ~= 'string' or not KNOWN[category] then return end
    if not Staff.Throttle(src, 'discordTest', 10000) then
        TriggerClientEvent('pop_admin:notify', src, 'Doucement, attends quelques secondes', 'error')
        return
    end
    local ok = Discord.Log(category, 'Test des logs', {
        { name = 'Staff', value = Discord.Who(src) },
    })
    if ok then
        TriggerClientEvent('pop_admin:notify', src, ('Message de test envoyé (%s)'):format(CAT_LABEL[category]), 'success')
    else
        TriggerClientEvent('pop_admin:notify', src, ('Aucun webhook pour %s'):format(CAT_LABEL[category]), 'error')
    end
end)

-- Export pour les autres ressources (catégories du §1.5 uniquement).
exports('DiscordLog', function(category, title, fields, description)
    if type(category) ~= 'string' or not KNOWN[category] then return false end
    if fields ~= nil and type(fields) ~= 'table' then fields = nil end
    return Discord.Log(category, title, fields, description)
end)
