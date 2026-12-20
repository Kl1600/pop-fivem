-- API d'applis tierces (exports.pop_computer:RegisterApp...) et exports serveur publics.
-- Le registre est en mémoire : aucune boucle, rien au repos.
-- luacheck: globals Computer

local Limits = Computer.Limits

local Apps = {}
Computer.Apps = Apps

local registry = {} -- [id] = définition validée (avec .resource)
local order = {}    -- ids dans l'ordre d'enregistrement

local DEFAULT_W, DEFAULT_H = 720, 480
local MIN_W, MAX_W, MIN_H, MAX_H = 360, 1400, 240, 900

------------------------------------------------------------------------
-- Validation
------------------------------------------------------------------------

local function validId(id)
    return type(id) == 'string' and #id >= 3 and #id <= 32 and id:match('^[a-z0-9_]+$') ~= nil
end

-- Motif Lua équivalent à un motif de fichier du manifest ('web/**', 'html/*.html').
local function globToPattern(glob)
    local out = glob:gsub('[%^%$%(%)%%%.%[%]%+%-%?]', '%%%0')
    out = out:gsub('%*%*', '\1'):gsub('%*', '[^/]*'):gsub('\1', '.*')
    return '^' .. out .. '$'
end

--- Vrai si `path` (relatif à la ressource) figure dans ses `files` (ou est sa ui_page).
local function inResourceFiles(resource, path)
    for _, key in ipairs({ 'file', 'ui_page' }) do
        local n = GetNumResourceMetadata(resource, key) or 0
        for i = 0, n - 1 do
            local entry = GetResourceMetadata(resource, key, i)
            if type(entry) == 'string' and path:match(globToPattern(entry)) then return true end
        end
    end
    return false
end

--- Url nui://<resource>/<chemin> sûre ; renvoie le chemin (sans ?query ni #ancre) ou nil.
local function nuiPath(url, resource)
    if type(url) ~= 'string' or #url > 200 or url:find('[%s"\'<>\\`]') or url:find('%.%.') then return nil end
    local prefix = 'nui://' .. resource .. '/'
    if url:sub(1, #prefix) ~= prefix then return nil end
    local path = url:sub(#prefix + 1):match('^([^?#]+)')
    return path
end

local function validJobs(jobs)
    if jobs == nil then return true end
    if type(jobs) == 'string' then return #jobs <= 32 end
    if type(jobs) ~= 'table' or not Computer.Payload(jobs, 512) then return false end
    for k, v in pairs(jobs) do
        if type(k) == 'number' then
            if type(v) ~= 'string' then return false end
        elseif type(k) ~= 'string' or type(v) ~= 'number' then
            return false
        end
    end
    return true
end

local function clamp(v, default, min, max)
    v = math.tointeger(tonumber(v)) or default
    return math.max(min, math.min(max, v))
end

--- Nom affiché : texts[Config.Locale][nameKey], sinon texts.en, sinon name, sinon l'id.
local function nameOf(def)
    local texts = def.texts
    if def.nameKey and type(texts) == 'table' then
        local t = type(texts[Config.Locale]) == 'table' and texts[Config.Locale][def.nameKey] or nil
        if type(t) ~= 'string' and type(texts.en) == 'table' then t = texts.en[def.nameKey] end
        if type(t) == 'string' then return t end
    end
    return def.name or def.id
end

------------------------------------------------------------------------
-- Registre
------------------------------------------------------------------------

--- Liste AppInfo autorisée pour `src` (natives, gestion si lancée, tierces selon jobs).
function Apps.List(src)
    local out = {}
    for _, id in ipairs(Computer.NativeApps) do
        if id == 'management' then
            local res = Config.Management.Resource
            if GetResourceState(res) == 'started' then
                out[#out + 1] = { id = id, native = true, page = ('nui://%s/%s'):format(res, Config.Management.Page) }
            end
        else
            out[#out + 1] = { id = id, native = true }
        end
    end
    for _, id in ipairs(order) do
        local a = registry[id]
        if a.jobs == nil or Bridge.HasJob(src, a.jobs) then
            out[#out + 1] = {
                id = a.id, name = nameOf(a), icon = a.icon, color = a.color,
                page = a.page, width = a.width, height = a.height,
            }
        end
    end
    return out
end

--- Envoie la liste à jour à chaque session ouverte.
function Apps.Broadcast()
    for src, s in pairs(Computer.Sessions) do
        if s.ready then TriggerClientEvent('pop_computer:client:apps', src, Apps.List(src)) end
    end
end

--- Vrai si `appId` est utilisable par `src` (native, ou tierce enregistrée et job respecté).
function Apps.Allowed(src, appId)
    if Computer.NativeSet[appId] then
        if appId == 'management' then return GetResourceState(Config.Management.Resource) == 'started' end
        return true
    end
    local a = registry[appId]
    return a ~= nil and (a.jobs == nil or Bridge.HasJob(src, a.jobs))
end

function Apps.Register(def, resource)
    if type(resource) ~= 'string' or resource == '' or resource == GetCurrentResourceName() then return false, 'bad_resource' end
    if type(def) ~= 'table' then return false, 'bad_definition' end
    if not validId(def.id) then return false, 'bad_id' end
    if Computer.NativeSet[def.id] then return false, 'id_taken' end
    local old = registry[def.id]
    if old and old.resource ~= resource then return false, 'id_taken' end
    if def.name == nil and def.nameKey == nil then return false, 'bad_name' end
    if def.name ~= nil and (type(def.name) ~= 'string' or #def.name == 0 or #def.name > 40) then return false, 'bad_name' end
    if def.nameKey ~= nil and (type(def.nameKey) ~= 'string' or #def.nameKey > 48) then return false, 'bad_name' end
    if def.texts ~= nil and (type(def.texts) ~= 'table' or not Computer.Payload(def.texts, 4096)) then return false, 'bad_texts' end

    local pagePath = nuiPath(def.page, resource)
    if not pagePath or not inResourceFiles(resource, pagePath) then return false, 'bad_page' end

    if def.icon ~= nil then
        if type(def.icon) ~= 'string' then return false, 'bad_icon' end
        if def.icon:find('://', 1, true) then
            if not nuiPath(def.icon, resource) then return false, 'bad_icon' end
        elseif not validId(def.icon) then
            return false, 'bad_icon'
        end
    end
    if def.color ~= nil and (type(def.color) ~= 'string' or not def.color:match('^#%x%x%x%x%x%x$')) then return false, 'bad_color' end
    if not validJobs(def.jobs) then return false, 'bad_jobs' end
    local onCall = def.onCall
    if onCall ~= nil and type(onCall) ~= 'function' and type(onCall) ~= 'table' then return false, 'bad_oncall' end

    registry[def.id] = {
        id = def.id, resource = resource, name = def.name, nameKey = def.nameKey, texts = def.texts,
        icon = def.icon, color = def.color, page = def.page, jobs = def.jobs, onCall = onCall,
        width = clamp(def.width, DEFAULT_W, MIN_W, MAX_W), height = clamp(def.height, DEFAULT_H, MIN_H, MAX_H),
    }
    if not old then order[#order + 1] = def.id end
    Computer.Log('app "%s" registered by %s', def.id, resource)
    Apps.Broadcast()
    return true
end

function Apps.Unregister(id, resource)
    local a = registry[id]
    if not a or a.resource ~= resource then return false end
    registry[id] = nil
    for i, v in ipairs(order) do
        if v == id then table.remove(order, i) break end
    end
    Apps.Broadcast()
    return true
end

local function unregisterResource(resource)
    local gone = false
    for i = #order, 1, -1 do
        if registry[order[i]].resource == resource then
            registry[order[i]] = nil
            table.remove(order, i)
            gone = true
        end
    end
    return gone
end

-- Ressource arrêtée : ses applis disparaissent. pop_management lancé ou arrêté : le Dock change aussi.
AddEventHandler('onResourceStop', function(resource)
    local gone = unregisterResource(resource)
    if gone or resource == Config.Management.Resource then Apps.Broadcast() end
end)

AddEventHandler('onResourceStart', function(resource)
    if resource == Config.Management.Resource then Apps.Broadcast() end
end)

------------------------------------------------------------------------
-- Appel de l'appli vers sa ressource
------------------------------------------------------------------------

Computer.SessionCallback('pop_computer:app:call', function(src, s, appId, action, data)
    if not validId(appId) then return Computer.Fail('app_unavailable') end
    local a = registry[appId]
    if not a then return Computer.Fail('app_unavailable') end
    if a.jobs ~= nil and not Bridge.HasJob(src, a.jobs) then return Computer.Fail('wrong_job') end
    if not a.onCall then return Computer.Fail('app_error') end
    if type(action) ~= 'string' or #action > 32 or not action:match('^[%w_.%-]+$') then return Computer.Fail('app_error') end
    if not Computer.Payload(data, Limits.appData) then return Computer.Fail('app_error') end

    -- Identité fournie par POP (src, computerId) ; l'appli ne reçoit aucune donnée de POP OS.
    local ok, res = pcall(a.onCall, src, s.computerId, action, data)
    if not ok then
        Computer.Log('onCall "%s" error: %s', appId, tostring(res))
        return Computer.Fail('app_error')
    end
    if res == nil then res = {} end
    if type(res) ~= 'table' or not Computer.Payload(res, Limits.appResult) then return Computer.Fail('app_error') end
    return { ok = true, data = res }
end)

------------------------------------------------------------------------
-- Exports serveur
------------------------------------------------------------------------

local function openSession(src)
    src = tonumber(src)
    local s = src and Computer.Sessions[src]
    if not s or not s.ready then return nil end
    return src, s
end

exports('GetApiVersion', function() return 1 end)

exports('RegisterApp', function(def) return Apps.Register(def, GetInvokingResource()) end)

exports('UnregisterApp', function(id) return Apps.Unregister(id, GetInvokingResource()) end)

exports('OpenApp', function(src, appId, data)
    local s
    src, s = openSession(src)
    if not s or type(appId) ~= 'string' or not Apps.Allowed(src, appId) then return false end
    if data ~= nil and (type(data) ~= 'table' or not Computer.Payload(data, Limits.openData)) then return false end
    TriggerClientEvent('pop_computer:client:openApp', src, appId, data or {})
    return true
end)

exports('AppEvent', function(src, appId, name, data)
    local s
    src, s = openSession(src)
    if not s then return false end
    local a = type(appId) == 'string' and registry[appId]
    if not a or a.resource ~= GetInvokingResource() then return false end
    if type(name) ~= 'string' or #name == 0 or #name > 32 then return false end
    if not Computer.Payload(data, Limits.eventData) then return false end
    if a.jobs ~= nil and not Bridge.HasJob(src, a.jobs) then return false end
    TriggerClientEvent('pop_computer:client:appEvent', src, appId, name, data)
    return true
end)

exports('IsUsing', function(src)
    local _, s = openSession(src)
    return s and s.computerId or nil
end)

exports('GetMailAddress', function(src)
    src = tonumber(src)
    if not src or not Computer.Ready then return nil end
    local s = Computer.Sessions[src]
    if s and s.ready then return s.address end
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return nil end
    local profile = Computer.EnsureProfile(src, identifier)
    return profile and profile.address or nil
end)

exports('SendMail', function(to, mail)
    if type(to) == 'string' and tonumber(to) then to = tonumber(to) end
    return Computer.Mail.System(to, mail, GetInvokingResource())
end)
