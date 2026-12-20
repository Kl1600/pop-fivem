-- Numéros : génération, annuaire commun pop_numbers, cache des joueurs en ligne (numéro <-> source).
-- Le numéro appartient au personnage (identifier du framework). Le cache est rempli au chargement du personnage.

Phone = Phone or {}
Phone.Numbers = {}
local N = Phone.Numbers
local S = PhoneShared

local users = {}    -- [src] = { identifier, number, settings, blocked, seen }
local byNumber = {} -- [number] = src

local function now() return os.time() end

--- Réglages par défaut d'un nouveau personnage.
function N.DefaultSettings()
    return { wall = Config.Wallpapers[1], ring = Config.Ringtones[1], vol = 70, silent = false, dark = true }
end

local function decode(s, default)
    if type(s) ~= 'string' or s == '' then return default end
    local ok, v = pcall(json.decode, s)
    if ok and type(v) == 'table' then return v end
    return default
end

--- Réglages lus en base, complétés et nettoyés (une valeur invalide reprend sa valeur par défaut).
function N.CleanSettings(raw)
    local d = N.DefaultSettings()
    local s = type(raw) == 'table' and raw or {}
    local out = {}
    local wall = s.wall
    out.wall = (type(wall) == 'string' and (S.IndexOf(Config.Wallpapers, wall) or wall:match('^photo:%d+$'))) and wall or d.wall
    out.ring = S.IndexOf(Config.Ringtones, s.ring) and s.ring or d.ring
    out.vol = S.Int(s.vol, 0, 100) or d.vol
    if type(s.silent) == 'boolean' then out.silent = s.silent else out.silent = d.silent end
    if type(s.dark) == 'boolean' then out.dark = s.dark else out.dark = d.dark end
    return out
end

local function cleanBlocked(raw)
    local out = {}
    for _, n in ipairs(type(raw) == 'table' and raw or {}) do
        if S.NumberValid(n) and #out < S.Limits.blocked then out[#out + 1] = n end
    end
    return out
end
N.CleanBlocked = cleanBlocked

--- Tire un numéro libre (5 essais). `taken(number)` dit s'il est déjà pris ailleurs (tablettes anciennes),
--- `claim(number)` le réserve dans l'annuaire et renvoie true s'il était libre. Renvoie le numéro ou nil.
function N.Generate(format, taken, claim, rnd)
    for _ = 1, 5 do
        local n = S.RandomNumber(format, rnd)
        if not taken(n) and claim(n) then return n end
    end
    return nil
end

--- Charge (ou crée) l'utilisateur du personnage de `src` et remplit le cache. Renvoie l'entrée, ou nil + clé d'erreur.
function N.Load(src)
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return nil, 'err_session' end
    local row = Phone.DB.GetUser(identifier)
    local t = now()
    if not row then
        -- Numéro déjà réservé pour ce personnage (création interrompue) : on le reprend.
        local number = Phone.DB.NumberOfOwner(identifier) or N.Generate(Config.NumberFormat, Phone.DB.TabletHas,
            function(n) return Phone.DB.ClaimNumber(n, identifier, t) end)
        if not number then
            print(('[pop_phone] ^1unable to generate a free phone number for %s after 5 tries (format %s)^7'):format(identifier, Config.NumberFormat))
            return nil, 'err_db'
        end
        Phone.DB.CreateUser(identifier, number, N.DefaultSettings(), t)
        row = Phone.DB.GetUser(identifier)
        if not row then return nil, 'err_db' end
    else
        Phone.DB.TouchUser(identifier, t)
    end
    N.Unload(src)
    local u = {
        identifier = identifier,
        number = row.number,
        settings = N.CleanSettings(decode(row.settings, {})),
        blocked = cleanBlocked(decode(row.blocked, {})),
        seen = tonumber(row.seen_calls) or 0,
    }
    users[src] = u
    byNumber[u.number] = src
    return u
end

--- Vide le cache de `src`.
function N.Unload(src)
    local u = users[src]
    if u and byNumber[u.number] == src then byNumber[u.number] = nil end
    users[src] = nil
end

--- Entrée du cache, revérifiée contre l'identifier courant (changement de personnage sans départ).
function N.Get(src)
    local u = users[src]
    if not u then return nil end
    local id = Bridge.GetIdentifier(src)
    if id ~= u.identifier then
        N.Unload(src)
        return nil
    end
    return u
end

function N.SourceOf(number)
    local src = byNumber[number]
    if src and users[src] and users[src].number == number then return src end
    return nil
end

function N.NumberOf(src)
    local u = users[src]
    return u and u.number or nil
end

--- true si le personnage qui a le numéro `owner` (cache ou base) a bloqué `number`.
function N.BlockedBy(blockedList, number)
    return S.IndexOf(blockedList, number) ~= nil
end

--- Liste des numéros bloqués d'une ligne `DB.Lookup` (le cache prime si le joueur est en ligne).
function N.BlockedOf(number, row)
    local src = N.SourceOf(number)
    if src then return users[src].blocked end
    return cleanBlocked(decode(row and row.blocked, {}))
end

function N.All() return users end
