-- Constantes et fonctions pures partagées par le client et le serveur (testées par tests/run.lua).

PhoneShared = {}
local S = PhoneShared

--- Relais NUI -> serveur : liste blanche exacte des callbacks `pop_phone:<nom>` (SPEC 5.2).
S.Relay = {
    ['settings:save'] = true,
    ['messages:threads'] = true, ['messages:thread'] = true, ['messages:send'] = true, ['messages:read'] = true,
    ['messages:block'] = true, ['messages:media'] = true,
    ['phone:call'] = true, ['phone:answer'] = true, ['phone:decline'] = true, ['phone:hangup'] = true,
    ['phone:history'] = true, ['phone:voicemail'] = true, ['phone:voicemails'] = true,
    ['contacts:list'] = true, ['contacts:save'] = true, ['contacts:delete'] = true,
    ['photos:capture'] = true, ['photos:save'] = true, ['photos:list'] = true, ['photos:get'] = true,
    ['photos:delete'] = true, ['photos:favorite'] = true, ['photos:thumb'] = true,
    ['bank:get'] = true, ['bank:transfer'] = true,
    ['services:call'] = true,
}

--- Ressources autorisées à appeler l'export serveur NetDeliver.
S.NetPeers = { 'pop_tablet' }

--- Identifiants des applis du téléphone (ordre de l'accueil : voir 7.4).
S.Apps = { 'telephone', 'messages', 'contacts', 'camera', 'photos', 'reglages', 'banque', 'services' }

--- Limites communes (caractères, nombres de lignes, octets).
S.Limits = {
    text = 500, voicemail = 300, preview = 80, serviceText = 200,
    contacts = 200, contactName = 60, contactNote = 200, blocked = 50,
    threads = 100, thread = 30, history = 50, voicemails = 30, transfers = 20, recent = 5, page = 30,
    photo = 200 * 1024, photoRaw = 1536 * 1024, thumb = 24 * 1024,
    relaySmall = 4 * 1024, relayPhoto = 1600 * 1024,
}

local BIG = 4294967295
S.BIG = BIG

--- true si `n` respecte le format (`#` = chiffre, tout autre caractère = littéral).
function S.NumberValid(n, format)
    format = format or (Config and Config.NumberFormat) or '###-####'
    if type(n) ~= 'string' or #n ~= #format then return false end
    for i = 1, #format do
        local f, c = format:sub(i, i), n:sub(i, i)
        if f == '#' then
            if not c:match('%d') then return false end
        elseif f ~= c then
            return false
        end
    end
    return true
end

--- Numéro aléatoire au format donné. `rnd(a, b)` est injectable pour les tests.
function S.RandomNumber(format, rnd)
    rnd = rnd or math.random
    return (format:gsub('#', function() return tostring(rnd(0, 9)) end))
end

--- Nombre entier dans [lo, hi], sinon nil (accepte 3.0, refuse 3.5, NaN, chaînes).
function S.Int(v, lo, hi)
    if type(v) ~= 'number' then return nil end
    local i = math.tointeger(v)
    if not i or i < lo or i > hi then return nil end
    return i
end

--- Texte valide : chaîne UTF-8, longueur (en caractères) dans [min, max], sans caractère de contrôle
--- (sauf `\n` si `multiline`). Renvoie true ou false + clé d'erreur.
function S.Text(s, min, max, multiline)
    if type(s) ~= 'string' then return false, 'err_payload' end
    local n = utf8.len(s)
    if not n then return false, 'err_payload' end
    if n < min then return false, 'err_payload' end
    if n > max then return false, 'err_too_large' end
    for i = 1, #s do
        local b = s:byte(i)
        if (b < 32 and not (multiline and b == 10)) or b == 127 then return false, 'err_payload' end
    end
    if min > 0 and not s:find('%S') then return false, 'err_payload' end
    return true
end

--- Nom court d'un script expéditeur (SendMessage) : 1 à 20 caractères, lettres, chiffres, espace.
function S.SysNameValid(s)
    return type(s) == 'string' and #s >= 1 and #s <= 20 and s:match('^[%w ]+$') ~= nil and s:find('%S') ~= nil
end

--- Aperçu d'un message (<= 80 caractères) : texte coupé proprement (UTF-8), ou libellé traduit pour photo / position.
function S.Preview(kind, body, label)
    if kind == 'photo' or kind == 'location' then return label or kind end
    body = body or ''
    if (utf8.len(body) or #body) <= S.Limits.preview then return body end
    local cut = utf8.offset(body, S.Limits.preview + 1)
    return cut and body:sub(1, cut - 1) or body:sub(1, S.Limits.preview)
end

--- Montant entier avec espace comme séparateur de milliers, suivi du symbole (`12 500 $`).
function S.FormatMoney(n, currency)
    local s = tostring(math.floor(tonumber(n) or 0))
    local neg = s:sub(1, 1) == '-'
    if neg then s = s:sub(2) end
    s = s:reverse():gsub('(%d%d%d)', '%1 '):reverse():gsub('^ ', '')
    return (neg and '-' or '') .. s .. ' ' .. (currency or '$')
end

--- Position `x,y` (une décimale) depuis des coordonnées.
function S.LocRef(x, y)
    return ('%.1f,%.1f'):format(x, y)
end

--- true si `ref` est une position 'x,y' valide.
function S.LocRefValid(ref)
    if type(ref) ~= 'string' or #ref > 32 then return false end
    local x, y = ref:match('^(%-?%d+%.?%d*),(%-?%d+%.?%d*)$')
    return x ~= nil and math.abs(tonumber(x)) <= 20000 and math.abs(tonumber(y)) <= 20000
end

--- Image data URI acceptée (webp, jpeg, png ; base64 strict).
function S.ImageValid(img)
    if type(img) ~= 'string' then return false end
    local mime = img:match('^data:image/(%a+);base64,[%w%+/=]+$')
    return mime == 'webp' or mime == 'jpeg' or mime == 'png'
end

--- Zone de recadrage { x, y, w, h } en fractions : renvoie la zone nettoyée ou nil.
function S.CropValid(c)
    if type(c) ~= 'table' then return nil end
    local function finite(v) return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge end
    local x, y, w, h = c.x, c.y, c.w, c.h
    if not (finite(x) and finite(y) and finite(w) and finite(h)) then return nil end
    if x < 0 or y < 0 or w <= 0.05 or h <= 0.05 then return nil end
    if x + w > 1 + 1e-6 or y + h > 1 + 1e-6 then return nil end
    return { x = x, y = y, w = w, h = h }
end

--- Index d'un élément dans une liste, sinon nil.
function S.IndexOf(list, v)
    for i, x in ipairs(list or {}) do if x == v then return i end end
    return nil
end
