-- luacheck: globals Logs
-- pop_logs : exports Send / SendPlayer, construction et nettoyage des embeds.
-- Rien n'est envoyé ici : l'embed est mis en file (server/queue.lua), l'appelant n'attend jamais.

local MAX_TITLE, MAX_NAME, MAX_VALUE, MAX_FOOTER = 256, 256, 1024, 2048
local MAX_FIELDS, MAX_CHARS = 25, 6000
local CONTROL = '[%z\1-\8\11\12\14-\31]'

local function debug(msg, ...)
    if Config.Debug then print(('[pop_logs] ' .. msg):format(...)) end
end

--- Retire les caractères de contrôle et coupe à `max` octets sans casser un caractère UTF-8.
function Logs.Clean(text, max)
    text = tostring(text):gsub(CONTROL, '')
    if #text > max then
        text = text:sub(1, max)
        for _ = 1, 3 do
            if utf8.len(text) then break end
            text = text:sub(1, -2)
        end
    end
    return text
end

local function validCategory(category)
    return type(category) == 'string' and #category >= 1 and #category <= 32
        and category:match('^[a-z0-9_]+$') ~= nil
end

local function categoryColor(category)
    return Config.Categories[category] or Config.Categories.default or 0
end

local function parseColor(color)
    if type(color) == 'number' then
        local n = math.tointeger(color)
        if n and n >= 0 and n <= 0xFFFFFF then return n end
    elseif type(color) == 'string' then
        local hex = color:match('^#(%x%x%x%x%x%x)$')
        if hex then return tonumber(hex, 16) end
    end
    return nil
end

local function makeField(name, value, inline)
    name = Logs.Clean(name == nil and '' or name, MAX_NAME)
    value = Logs.Clean(value == nil and '' or value, MAX_VALUE)
    return { name = name ~= '' and name or '-', value = value ~= '' and value or '-', inline = inline == true }
end

-- Liste { { name, value, inline }, ... } ou table clé → valeur (triée par clé, inline).
local function normalizeFields(fields, out)
    if type(fields) ~= 'table' then return out end
    if fields[1] ~= nil then
        for _, f in ipairs(fields) do
            if #out >= MAX_FIELDS then break end
            if type(f) == 'table' then out[#out + 1] = makeField(f.name, f.value, f.inline) end
        end
    else
        local keys = {}
        for k in pairs(fields) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, k in ipairs(keys) do
            if #out >= MAX_FIELDS then break end
            out[#out + 1] = makeField(k, fields[k], true)
        end
    end
    return out
end

--- Construit l'embed (limites Discord respectées, 6000 caractères au plus).
--- opts : { footer = 'texte du pied', description = 'texte' } (usage interne).
function Logs.BuildEmbed(category, title, fields, color, opts)
    opts = opts or {}
    local embed = {
        title = Logs.Clean(title, MAX_TITLE),
        color = parseColor(color) or categoryColor(category),
        footer = { text = Logs.Clean(opts.footer or (Config.ServerName .. ' · ' .. category), MAX_FOOTER) },
        timestamp = os.date('!%Y-%m-%dT%H:%M:%SZ'),
    }
    if opts.description then embed.description = Logs.Clean(opts.description, 4096) end
    -- Champs ajoutés tant que l'embed reste sous 6000 caractères.
    local budget = MAX_CHARS - Logs.EmbedSize(embed)
    local list = {}
    for _, f in ipairs(fields or {}) do
        local size = #f.name + #f.value
        if size > budget then break end
        budget = budget - size
        list[#list + 1] = f
    end
    if #list > 0 then embed.fields = list end
    return embed
end

--- Envoi commun. `fields` déjà normalisés (liste de champs propres).
function Logs.Push(category, title, fields, color, opts)
    if not validCategory(category) then return false end
    if type(title) ~= 'string' or title == '' then return false end
    if not Logs.HasWebhook(category) then
        debug('no webhook for "%s", log ignored', category)
        return false
    end
    return Logs.Enqueue(category, Logs.BuildEmbed(category, title, fields, color, opts))
end

------------------------------------------------------------------------
-- Bloc joueur
------------------------------------------------------------------------

local function safe(fn, ...)
    local ok, res = pcall(fn, ...)
    if ok then return res end
    return nil
end

local function playerLabel(src)
    local cfx = GetPlayerName(src)
    local char = safe(Bridge.GetName, src)
    if type(char) ~= 'string' or char == '' then return cfx end
    if char == cfx then return char end
    return ('%s (%s)'):format(char, cfx)
end

local function identifiers(src)
    local lines = {}
    for _, kind in ipairs(Config.Identifiers or {}) do
        local id = safe(GetPlayerIdentifierByType, src, kind)
        if type(id) == 'string' and id ~= '' then
            if kind == 'discord' then
                local num = id:match('^discord:(%d+)$')
                if num then id = ('%s <@%s>'):format(id, num) end
            end
            lines[#lines + 1] = id
        end
    end
    return #lines > 0 and table.concat(lines, '\n') or L('field_unknown')
end

local function jobLabel(src)
    if not Config.ShowJob then return nil end
    local job = safe(Bridge.GetJob, src)
    if type(job) ~= 'table' or not job.name or job.name == 'unemployed' then return nil end
    local label = tostring(job.label or job.name)
    if job.gradeLabel and job.gradeLabel ~= '' then
        label = ('%s (%s)'):format(label, tostring(job.gradeLabel))
    end
    return label
end

--- Champs « joueur » d'un src (nom, ID, identifiants, métier). Joueur inconnu : field_unknown.
function Logs.PlayerFields(src)
    src = tonumber(src)
    local out = {}
    if not src or src <= 0 or not GetPlayerName(src) then
        local unknown = L('field_unknown')
        out[1] = makeField(L('field_player'), unknown, true)
        out[2] = makeField(L('field_id'), unknown, true)
        out[3] = makeField(L('field_identifiers'), unknown, false)
        return out
    end
    out[1] = makeField(L('field_player'), playerLabel(src), true)
    out[2] = makeField(L('field_id'), tostring(src), true)
    out[3] = makeField(L('field_identifiers'), identifiers(src), false)
    local job = jobLabel(src)
    if job then out[4] = makeField(L('field_job'), job, true) end
    return out
end

--- Nom affiché d'un joueur suivi de son ID (tueur d'une mort, par exemple).
function Logs.PlayerName(src)
    return ('%s (%s)'):format(playerLabel(src) or L('field_unknown'), tostring(src))
end

------------------------------------------------------------------------
-- Exports
------------------------------------------------------------------------

local function send(category, title, fields, color)
    return Logs.Push(category, title, normalizeFields(fields, {}), color)
end

local function sendPlayer(category, title, src, fields, color, opts)
    if not validCategory(category) or not Logs.HasWebhook(category) then return false end
    local list = Logs.PlayerFields(src)
    normalizeFields(fields, list)
    return Logs.Push(category, title, list, color, opts)
end

Logs.SendPlayer = sendPlayer

local function protected(fn)
    return function(...)
        local ok, res = pcall(fn, ...)
        if not ok then
            print(('[pop_logs] export error: %s'):format(tostring(res)))
            return false
        end
        return res == true
    end
end

exports('Send', protected(send))
exports('SendPlayer', protected(function(category, title, src, fields, color)
    return sendPlayer(category, title, src, fields, color)
end))
