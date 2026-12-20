-- Contrôles communs à chaque callback (SPEC section 11) : joueur chargé, objet porté, vivant, charge utile, débit.
-- Aucun cache de confiance : tout est revérifié à chaque appel.

Phone = Phone or {}
Phone.Limits = {}
local Lim = Phone.Limits

local buckets = {} -- [src][name] = { start, n }

--- Limite par action : au plus `n` appels par fenêtre de `window` secondes (1 par défaut). true si autorisé.
function Lim.Allow(src, name, n, window, t)
    if not n then return true end
    window = window or 1
    t = t or os.time()
    local mine = buckets[src]
    if not mine then
        mine = {}
        buckets[src] = mine
    end
    local b = mine[name]
    if not b or t - b.start >= window then
        mine[name] = { start = t, n = 1 }
        return true
    end
    if b.n >= n then return false end
    b.n = b.n + 1
    return true
end

function Lim.Forget(src)
    buckets[src] = nil
end

--- Refus standard ; `extra` complète la réponse (ex. callId, wait).
function Phone.Fail(err, extra)
    local r = { ok = false, err = err }
    if extra then for k, v in pairs(extra) do r[k] = v end end
    if Config.Debug then print(('[pop_phone] refused: %s'):format(tostring(err))) end
    return r
end

--- true si l'objet est exigé sur ce serveur (inventaire à objets détecté et Config.Item actif).
function Phone.ItemRequired()
    return Config.Item ~= false and Config.Item ~= nil and Bridge.Inventory ~= 'none' and Bridge.Framework ~= 'standalone'
end

--- true si le joueur porte le téléphone (ou si l'objet n'est pas exigé).
function Phone.Carries(src)
    if not Phone.ItemRequired() then return true end
    return Bridge.HasItem(src, Config.Item) == true
end

--- Taille JSON d'une charge (0 si nil).
function Phone.Size(data)
    if data == nil then return 0 end
    local ok, s = pcall(json.encode, data)
    return ok and #s or math.huge
end

--- Garde commune. opts = { name, rate?, window?, payload?, maxBytes?, allowDead?, noItem? }.
--- Renvoie l'entrée du cache (identifier, number, settings, blocked) ou nil + clé d'erreur.
function Phone.Guard(src, opts)
    opts = opts or {}
    if not src or not Bridge.GetPlayer(src) then return nil, 'err_session' end
    local u = Phone.Numbers.Get(src)
    if not u then return nil, 'err_session' end
    if not opts.noItem and not Phone.Carries(src) then return nil, 'err_no_item' end
    if not opts.allowDead and Bridge.IsDead(src) then return nil, 'err_dead' end
    if opts.maxBytes and Phone.Size(opts.payload) > opts.maxBytes then return nil, 'err_too_large' end
    if opts.rate and not Lim.Allow(src, opts.name or '?', opts.rate, opts.window) then return nil, 'err_rate' end
    return u
end

