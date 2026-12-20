-- Fonctions communes du serveur : sessions, Computer.Guard, nettoyage des textes, utilitaires.
-- Aucune boucle ni minuterie : tout est calculé à la demande.
-- luacheck: globals Computer

Computer = Computer or {}

local RES = GetCurrentResourceName()

Computer.Ready = false   -- vrai quand les tables SQL sont prêtes et les ordinateurs posés chargés
Computer.Sessions = {}   -- [src] = { computerId, identifier, address, name, wallpaper, ready }
Computer.InUse = {}      -- [computerId] = src
Computer.Placed = {}     -- [id (entier)] = { id, owner, x, y, z, h }

------------------------------------------------------------------------
-- Journal et réponses
------------------------------------------------------------------------

--- Journal des actions sensibles (console, seulement si Config.Debug).
function Computer.Log(msg, ...)
    if not Config.Debug then return end
    local ok, text = pcall(string.format, msg, ...)
    print(('[%s] %s'):format(RES, ok and text or msg))
end

--- Réponse d'échec : { ok = false, err = '<clé de locale>', arg = valeur facultative du %s / %d }.
function Computer.Fail(err, arg)
    return { ok = false, err = err or 'error', arg = arg }
end

------------------------------------------------------------------------
-- Ensembles et validation
------------------------------------------------------------------------

local function toSet(list)
    local set = {}
    for _, v in ipairs(list) do set[v] = true end
    return set
end

Computer.NativeSet = toSet(Computer.NativeApps)
Computer.CategorySet = toSet(Computer.AdCategories)

function Computer.IsWallpaper(id)
    if type(id) ~= 'string' then return false end
    for _, w in ipairs(Config.Wallpapers) do
        if w == id then return true end
    end
    return false
end

--- Fond valide, sinon le premier de Config.Wallpapers (valeur vide ou config modifiée).
function Computer.Wallpaper(id)
    if Computer.IsWallpaper(id) then return id end
    return Config.Wallpapers[1] or ''
end

--- Identifiant SQL strictement positif, ou nil.
function Computer.Id(v)
    if math.type(v) ~= 'integer' or v <= 0 or v > 4294967295 then return nil end
    return v
end

--- Entier borné (accepte 12.0), ou nil.
function Computer.Int(v, min, max)
    if type(v) ~= 'number' then return nil end
    local n = math.tointeger(v)
    if not n or n < min or n > max then return nil end
    return n
end

-- Octets que `%s` reconnaît : tabulation, retours à la ligne, VT, FF, CR, espace.
local function isSpace(b) return b == 32 or (b >= 9 and b <= 13) end

--- Retire les blancs au début et à la fin (deux boucles linéaires, sans motif coûteux).
function Computer.Trim(s)
    local n = #s
    local first, last = n + 1, n
    for i = 1, n do
        if not isSpace(s:byte(i)) then first = i break end
    end
    for i = n, first, -1 do
        if not isSpace(s:byte(i)) then last = i break end
        last = i - 1
    end
    return s:sub(first, last)
end

--- Coupe une chaîne UTF-8 valide à `max` caractères.
function Computer.Cut(s, max)
    local off = utf8.offset(s, max + 1)
    if off then return s:sub(1, off - 1) end
    return s
end

--- Nettoie un texte reçu du client.
--- opts : max (caractères), multiline (garde \n et \t), required (vide refusé), cut (coupe au lieu de refuser).
--- Renvoie le texte propre, ou nil + clé d'erreur (+ argument).
function Computer.Text(v, opts)
    if v == nil then v = '' end
    if type(v) ~= 'string' then return nil, 'error' end
    local max = opts.max
    -- Garde-fou avant tout traitement : 4 octets max par caractère UTF-8 (marge double si on coupe).
    if #v > max * (opts.cut and 8 or 4) + 64 then return nil, 'text_too_long', max end
    -- Caractères de contrôle retirés, sauf \n et \t en multiligne.
    if opts.multiline then
        v = v:gsub('\r\n', '\n'):gsub('[\0-\8\11-\31\127]', '')
    else
        v = v:gsub('[\9\10]', ' '):gsub('[\0-\8\11-\31\127]', '')
    end
    if not utf8.len(v) then return nil, 'error' end
    v = Computer.Trim(v)
    local len = utf8.len(v)
    if len > max then
        if not opts.cut then return nil, 'text_too_long', max end
        v = Computer.Trim(Computer.Cut(v, max))
    end
    if opts.required and v == '' then return nil, opts.requiredErr or 'title_required' end
    return v
end

------------------------------------------------------------------------
-- Taille des charges utiles (applis tierces)
------------------------------------------------------------------------

--- Taille JSON en octets, ou nil si la valeur ne s'encode pas (fonction, table mixte, trop profonde...).
function Computer.JsonSize(v)
    if v == nil then return 0 end
    local ok, s = pcall(json.encode, v)
    if not ok or type(s) ~= 'string' then return nil end
    return #s
end

function Computer.Payload(v, max)
    local n = Computer.JsonSize(v)
    return n ~= nil and n <= max
end

------------------------------------------------------------------------
-- Anti-spam interne (en plus de Config.CallbackRateLimit) et verrous
------------------------------------------------------------------------

local windows = {} -- [clé][nom] = { t, n }

--- `max` appels par seconde pour la clé donnée (source, ressource...).
function Computer.Rate(key, name, max)
    local now = os.time()
    local byName = windows[key]
    if not byName then byName = {} windows[key] = byName end
    local w = byName[name]
    if not w or w.t ~= now then
        byName[name] = { t = now, n = 1 }
        return true
    end
    w.n = w.n + 1
    return w.n <= max
end

function Computer.ForgetRate(key)
    windows[key] = nil
end

local locks = {}

--- Pose un verrou (opération en cours). Renvoie false si déjà pris.
function Computer.Lock(key)
    if locks[key] then return false end
    locks[key] = true
    return true
end

function Computer.Unlock(key)
    locks[key] = nil
end

------------------------------------------------------------------------
-- Ordinateurs
------------------------------------------------------------------------

--- Ordinateur connu du serveur : { coords = vector3, jobs, placed = entrée SQL ou nil }, ou nil.
--- Les coordonnées viennent toujours de la config ou de la base, jamais du client.
function Computer.GetComputer(computerId)
    if type(computerId) ~= 'string' or #computerId > 12 or not computerId:match('^[cp]%d+$') then return nil end
    local kind, num = computerId:sub(1, 1), math.tointeger(tonumber(computerId:sub(2)))
    if not num then return nil end
    if kind == 'c' then
        local c = Config.Computers[num]
        if type(c) ~= 'table' or not c.coords then return nil end
        return { coords = vector3(c.coords.x, c.coords.y, c.coords.z), jobs = c.jobs }
    end
    local p = Computer.Placed[num]
    if not p then return nil end
    return { coords = vector3(p.x, p.y, p.z), placed = p }
end

--- Source du joueur en ligne dont le personnage a cet identifiant, ou nil.
function Computer.FindSource(identifier)
    if not identifier then return nil end
    for src, s in pairs(Computer.Sessions) do
        if s.identifier == identifier then return src end
    end
    for _, src in ipairs(Bridge.GetPlayers()) do
        if Bridge.GetIdentifier(src) == identifier then return tonumber(src) end
    end
    return nil
end

------------------------------------------------------------------------
-- Sessions
------------------------------------------------------------------------

--- Ferme la session de `src` et libère l'ordinateur.
--- notify : envoie pop_computer:client:close (avec reasonKey facultative) au joueur.
function Computer.CloseSession(src, reasonKey, notify)
    local s = Computer.Sessions[src]
    if s then
        Computer.Sessions[src] = nil
        if Computer.InUse[s.computerId] == src then Computer.InUse[s.computerId] = nil end
    end
    if notify then TriggerClientEvent('pop_computer:client:close', src, reasonKey) end
    return s ~= nil
end

--- Contrôle commun à tous les callbacks « Session » (SPEC section 12).
--- Renvoie la session, ou nil + réponse d'échec (la session est alors fermée côté serveur et client).
function Computer.Guard(src)
    local s = Computer.Sessions[src]
    if not s or not s.ready then
        Computer.CloseSession(src, nil, true)
        return nil, Computer.Fail('error')
    end
    if Bridge.GetIdentifier(src) ~= s.identifier then
        Computer.CloseSession(src, 'computer_closed', true)
        return nil, Computer.Fail('error')
    end
    local comp = Computer.GetComputer(s.computerId)
    if not comp then
        Computer.CloseSession(src, 'computer_not_found', true)
        return nil, Computer.Fail('error')
    end
    if not Bridge.IsNear(src, comp.coords, Config.InteractDistance + 2.0) then
        Computer.CloseSession(src, 'too_far', true)
        return nil, Computer.Fail('too_far')
    end
    if Bridge.IsDead(src) then
        Computer.CloseSession(src, 'computer_closed', true)
        return nil, Computer.Fail('error')
    end
    return s
end

--- Enregistre un callback « Session » : Guard d'abord, puis fn(src, session, ...).
--- Toute réponse est une table ; une erreur Lua devient { ok = false, err = 'error' }.
function Computer.SessionCallback(name, fn)
    Callback.Register(name, function(src, ...)
        local s, fail = Computer.Guard(src)
        if not s then return fail end
        local res = table.pack(pcall(fn, src, s, ...))
        if not res[1] then
            print(('[%s] %s error: %s'):format(RES, name, tostring(res[2])))
            return Computer.Fail('error')
        end
        return type(res[2]) == 'table' and res[2] or Computer.Fail('error')
    end)
end
