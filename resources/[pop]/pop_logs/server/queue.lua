-- luacheck: globals Logs
-- pop_logs : webhooks (convars), file d'attente par URL, envoi HTTP et limite de débit de Discord.
-- Les URL ne sont jamais affichées : les messages console citent les catégories.

Logs = {}

Logs.Hooks = {}     -- [url] = { queue, nextAt, sending, disabled, dropped, tries, categories }
Logs.Webhooks = {}  -- [catégorie] = url | false (cache de la convar, même vide)

local MAX_BATCH = 10      -- embeds par message (limite Discord)
local MAX_CHARS = 6000    -- caractères par message, tous embeds confondus (limite Discord)
local LOOP_WAIT = 250

local PREFIXES = {
    'https://discord.com/api/webhooks/',
    'https://discordapp.com/api/webhooks/',
    'https://ptb.discord.com/api/webhooks/',
    'https://canary.discord.com/api/webhooks/',
}

local function debug(msg, ...)
    if Config.Debug then print(('[pop_logs] ' .. msg):format(...)) end
end

local function isDiscordUrl(url)
    for i = 1, #PREFIXES do
        local p = PREFIXES[i]
        if url:sub(1, #p) == p and #url > #p then return true end
    end
    return false
end

-- Lit la convar d'une catégorie. Renvoie l'URL ou false (absente ou refusée).
local function readConvar(category)
    local url = GetConvar('pop_logs_webhook_' .. category, ''):gsub('^%s+', ''):gsub('%s+$', '')
    if url == '' then return false end
    if not isDiscordUrl(url) then
        print(('[pop_logs] webhook for "%s" is not a Discord webhook URL, ignored'):format(category))
        return false
    end
    return url
end

local function hookState(url)
    local h = Logs.Hooks[url]
    if not h then
        h = { queue = {}, nextAt = 0, sending = false, disabled = false, dropped = 0, tries = 0, categories = {} }
        Logs.Hooks[url] = h
    end
    return h
end

-- URL propre à la catégorie (sans repli), lue une seule fois puis mise en cache.
local function ownUrl(category)
    local url = Logs.Webhooks[category]
    if url == nil then
        url = readConvar(category)
        Logs.Webhooks[category] = url
        if url then hookState(url).categories[category] = true end
    end
    return url or nil
end

--- URL utilisée par une catégorie : la sienne, sinon celle de 'default'. nil si aucune.
function Logs.GetUrl(category)
    return ownUrl(category) or ownUrl('default')
end

--- Vrai si un log de cette catégorie partirait (webhook trouvé et non désactivé).
function Logs.HasWebhook(category)
    local url = Logs.GetUrl(category)
    return url ~= nil and not Logs.Hooks[url].disabled
end

local function sortedKeys(t)
    local out = {}
    for k in pairs(t) do out[#out + 1] = k end
    table.sort(out)
    return out
end

local function categoryList(h)
    local list = sortedKeys(h.categories)
    return #list > 0 and table.concat(list, ', ') or 'default'
end

--- (Re)lit toutes les convars des catégories de Config.Categories. Les files sont gardées,
--- les webhooks désactivés sont réactivés. Les catégories inconnues seront relues à leur prochain usage.
function Logs.Load()
    Logs.Webhooks = {}
    for _, h in pairs(Logs.Hooks) do
        h.disabled = false
        h.tries = 0
    end
    local loaded = {}
    for category in pairs(Config.Categories) do
        if type(category) == 'string' and ownUrl(category) then loaded[#loaded + 1] = category end
    end
    table.sort(loaded)
    if #loaded == 0 then
        print('[pop_logs] no webhook set, logs are disabled (see README)')
    else
        print(('[pop_logs] %d webhook(s) loaded: %s'):format(#loaded, table.concat(loaded, ', ')))
    end
end

------------------------------------------------------------------------
-- File d'attente
------------------------------------------------------------------------

local running = false
local pump

local function startLoop()
    if running then return end
    running = true
    CreateThread(function()
        while pump() do Wait(LOOP_WAIT) end
        running = false
    end)
end

--- Taille d'un embed au sens de la limite de 6000 caractères (octets : plus prudent que les caractères).
function Logs.EmbedSize(embed)
    local n = #(embed.title or '') + #(embed.description or '') + #((embed.footer and embed.footer.text) or '')
    if embed.fields then
        for i = 1, #embed.fields do
            n = n + #embed.fields[i].name + #embed.fields[i].value
        end
    end
    return n
end

local function push(h, embed, category)
    local q = h.queue
    if #q >= Config.Queue.MaxSize then
        table.remove(q, 1)
        h.dropped = h.dropped + 1
    end
    q[#q + 1] = { embed = embed, size = Logs.EmbedSize(embed), category = category }
end

--- Met un embed en file pour la catégorie. Renvoie false si la catégorie n'a pas de webhook actif.
function Logs.Enqueue(category, embed)
    local url = Logs.GetUrl(category)
    if not url then return false end
    local h = hookState(url)
    if h.disabled then return false end
    h.categories[category] = true
    push(h, embed, category)
    startLoop()
    return true
end

-- Une fois la file vidée après des pertes : un seul embed qui annonce combien de logs ont été ignorés.
local function reportDropped(h)
    if h.dropped <= 0 or #h.queue > 0 then return end
    local n = h.dropped
    h.dropped = 0
    push(h, {
        title = L('title_dropped'),
        description = L('dropped_text', n),
        color = Config.Categories.default,
        fields = { { name = L('field_count'), value = tostring(n), inline = true } },
        footer = { text = Config.ServerName .. ' · ' .. categoryList(h) },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    }, 'default')
end

-- Remet le lot en tête de file (429, erreur réseau ou 5xx).
local function requeue(h, batch)
    local q = h.queue
    table.move(q, 1, #q, #batch + 1)
    table.move(batch, 1, #batch, 1, q)
    -- File trop longue après remise en tête : on retire les plus anciens au-delà de MaxSize.
    while #q > Config.Queue.MaxSize do
        table.remove(q, #batch + 1)
        h.dropped = h.dropped + 1
    end
end

local function lowerHeaders(headers)
    local out = {}
    if type(headers) == 'table' then
        for k, v in pairs(headers) do out[tostring(k):lower()] = v end
    end
    return out
end

local function retryAfter(body, headers)
    if type(body) == 'string' and body ~= '' then
        local ok, data = pcall(json.decode, body)
        if ok and type(data) == 'table' and tonumber(data.retry_after) then
            return tonumber(data.retry_after)
        end
    end
    return tonumber(headers['retry-after']) or 5
end

local function countByCategory(batch)
    local counts = {}
    for i = 1, #batch do
        local c = batch[i].category
        counts[c] = (counts[c] or 0) + 1
    end
    return counts
end

local function onResponse(url, h, batch, status, body, headers, errData)
    h.sending = false
    local now = GetGameTimer()
    status = tonumber(status) or 0
    headers = lowerHeaders(headers)
    body = body or errData
    local cats = categoryList(h)

    if status >= 200 and status < 300 then
        h.tries = 0
        if headers['x-ratelimit-remaining'] == '0' and tonumber(headers['x-ratelimit-reset-after']) then
            h.nextAt = now + math.ceil(tonumber(headers['x-ratelimit-reset-after']) * 1000)
        else
            h.nextAt = now + Config.Queue.Interval
        end
        for category, count in pairs(countByCategory(batch)) do
            TriggerEvent('pop_logs:server:sent', category, count)
        end
        debug('sent %d log(s) for "%s"', #batch, cats)
        reportDropped(h)
    elseif status == 429 then
        requeue(h, batch)
        h.nextAt = now + math.ceil(retryAfter(body, headers) * 1000) + 250
        debug('rate limited on "%s", retry in %d ms', cats, h.nextAt - now)
    elseif status == 0 or status >= 500 then
        h.tries = h.tries + 1
        if h.tries > Config.Queue.Retries then
            h.tries = 0
            h.nextAt = now + Config.Queue.Interval
            print(('[pop_logs] gave up on %d logs for "%s" (HTTP %d)'):format(#batch, cats, status))
            reportDropped(h)
        else
            requeue(h, batch)
            h.nextAt = now + 2000 * h.tries
        end
    elseif status == 401 or status == 403 or status == 404 then
        h.disabled = true
        h.queue = {}
        h.dropped = 0
        h.tries = 0
        print(('[pop_logs] webhook for "%s" rejected (HTTP %d), disabled until pop_logs_reload'):format(cats, status))
    else
        h.tries = 0
        h.nextAt = now + Config.Queue.Interval
        local text = type(body) == 'string' and body:sub(1, 200) or ''
        print(('[pop_logs] Discord refused a message for "%s": %s'):format(cats, text))
        reportDropped(h)
    end

    if #h.queue > 0 and not h.disabled then startLoop() end
end

local function sendBatch(url, h)
    local q = h.queue
    local batch, embeds, total = {}, {}, 0
    while #batch < MAX_BATCH and q[1] do
        local item = q[1]
        -- Le premier embed part toujours (il ne dépasse jamais seul : voir server/api.lua).
        if #batch > 0 and total + item.size > MAX_CHARS then break end
        total = total + item.size
        table.remove(q, 1)
        batch[#batch + 1] = item
        embeds[#embeds + 1] = item.embed
    end
    h.sending = true
    local payload = json.encode({ username = Config.Username, embeds = embeds, allowed_mentions = { parse = {} } })
    PerformHttpRequest(url, function(status, body, headers, errData)
        local ok, err = pcall(onResponse, url, h, batch, status, body, headers, errData)
        if not ok then
            h.sending = false
            print(('[pop_logs] internal error after sending for "%s": %s'):format(categoryList(h), tostring(err)))
        end
    end, 'POST', payload, { ['Content-Type'] = 'application/json' })
end

-- Un tour de boucle. Renvoie true tant qu'il reste du travail (file non vide ou requête en cours).
pump = function()
    local now = GetGameTimer()
    local pending = false
    for url, h in pairs(Logs.Hooks) do
        if not h.disabled and #h.queue > 0 and not h.sending and now >= h.nextAt then
            sendBatch(url, h)
        end
        if h.sending or (not h.disabled and #h.queue > 0) then pending = true end
    end
    return pending
end
