-- Ouverture / fermeture, profils, ordinateurs posés, objet utilisable, commande admin, joueurs.
-- luacheck: globals Computer

local DB = Computer.DB

local ADMIN_OWNER = '__admin'
local PLACE_WINDOW = 70     -- secondes : la pose côté client dure 60 s max
local MIN_SPACING = 1.0     -- mètres entre deux ordinateurs
local PLACE_REACH = 5.0     -- mètres entre le joueur et le point de pose

-- Poses autorisées par le serveur : [src] = { mode = 'item' | 'admin', at = os.time() }.
-- NOTE: le drapeau `admin` du client est ignoré ; le mode vient de ce qui a lancé la pose (objet ou commande).
local pendingPlace = {}

------------------------------------------------------------------------
-- Profils et adresses mail
------------------------------------------------------------------------

-- Lettres accentuées les plus courantes -> ASCII (minuscules et majuscules).
local ACCENTS = {
    a = 'àáâãäåāăąÀÁÂÃÄÅĀĂĄ', c = 'çćčĉÇĆČĈ', d = 'ďđĎĐ', e = 'èéêëēĕėęěÈÉÊËĒĔĖĘĚ',
    g = 'ğĝġģĞĜĠĢ', i = 'ìíîïĩīĭįıÌÍÎÏĨĪĬĮİ', l = 'łľĺļŁĽĹĻ', n = 'ñńňņÑŃŇŅ',
    o = 'òóôõöøōŏőÒÓÔÕÖØŌŎŐ', r = 'ŕřŗŔŘŖ', s = 'śšşŝșŚŠŞŜȘß', t = 'ťţțŤŢȚ',
    u = 'ùúûüũūŭůűųÙÚÛÜŨŪŬŮŰŲ', y = 'ýÿŷÝŸŶ', z = 'źżžŹŻŽ',
}
local FOLD = {}
for ascii, list in pairs(ACCENTS) do
    for _, cp in utf8.codes(list) do FOLD[cp] = ascii end
end

-- Partie locale d'adresse : minuscules, accents retirés, [a-z0-9] seulement, mots joints par '.', 30 car. max.
local function localPart(name)
    if type(name) ~= 'string' or not utf8.len(name) then return '' end
    local buf = {}
    for _, cp in utf8.codes(name) do
        if cp < 128 then
            buf[#buf + 1] = string.char(cp):lower()
        else
            buf[#buf + 1] = FOLD[cp] or ' '
        end
    end
    local words = {}
    for w in table.concat(buf):gmatch('[a-z0-9]+') do words[#words + 1] = w end
    local out = table.concat(words, '.'):sub(1, 30)
    return (out:gsub('%.+$', ''))
end

local function withDomain(loc)
    return ('%s@%s'):format(loc, Config.Mail.Domain)
end

-- Adresse libre : nom, puis suffixes 2..5, puis user + 6 chiffres.
local function freeAddress(base)
    if base == '' then base = ('user%04d'):format(math.random(0, 9999)) end
    for i = 1, 5 do
        local suffix = i == 1 and '' or tostring(i)
        local candidate = withDomain(base:sub(1, 30 - #suffix):gsub('%.+$', '') .. suffix)
        if not DB.AddressExists(candidate) then return candidate end
    end
    for _ = 1, 5 do
        local candidate = withDomain(('user%06d'):format(math.random(0, 999999)))
        if not DB.AddressExists(candidate) then return candidate end
    end
    return nil
end

local function characterName(src, fallback)
    local name = Bridge.GetName(src)
    if type(name) ~= 'string' then return fallback end
    name = Computer.Text(name, { max = 64 , cut = true })
    if not name or name == '' then return fallback end
    return name
end

--- Profil du personnage (créé à la première demande). Renvoie { address, name, wallpaper } ou nil.
--- Le nom est mis à jour s'il a changé ; l'adresse ne change jamais.
function Computer.EnsureProfile(src, identifier)
    local p = DB.GetProfile(identifier)
    if p then
        local name = characterName(src, p.name)
        if name ~= p.name then
            DB.SetProfileName(identifier, name)
            p.name = name
        end
        return { address = p.address, name = p.name, wallpaper = Computer.Wallpaper(p.wallpaper) }
    end
    local base = localPart(Bridge.GetName(src))
    for _ = 1, 3 do
        local address = freeAddress(base)
        if not address then break end
        local name = characterName(src, address:match('^[^@]+'))
        if DB.InsertProfile(identifier, address, name, '') then
            Computer.Log('profile created %s -> %s', identifier, address)
            return { address = address, name = name, wallpaper = Computer.Wallpaper('') }
        end
        -- Insertion refusée : adresse prise entre-temps, ou profil créé par une autre requête.
        p = DB.GetProfile(identifier)
        if p then return { address = p.address, name = p.name, wallpaper = Computer.Wallpaper(p.wallpaper) } end
    end
    return nil
end

------------------------------------------------------------------------
-- Ouverture
------------------------------------------------------------------------

local function directoryBoot()
    local out = {}
    for i, d in ipairs(Config.Directory) do
        out[i] = { label = d.label, info = d.info or '', phone = d.phone or '', hasGps = d.coords ~= nil }
    end
    return out
end

local function waitReady()
    for _ = 1, 32 do
        if Computer.Ready then return true end
        Wait(250)
    end
    return Computer.Ready
end

Callback.Register('pop_computer:open', function(src, computerId)
    if not Computer.Ready then return Computer.Fail('error') end
    local comp = Computer.GetComputer(computerId)
    if not comp then return Computer.Fail('computer_not_found') end
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return Computer.Fail('error') end
    if Bridge.IsDead(src) then return Computer.Fail('error') end
    if not Bridge.IsNear(src, comp.coords, Config.InteractDistance + 1.0) then return Computer.Fail('too_far') end
    if comp.jobs ~= nil and not Bridge.HasJob(src, comp.jobs) then return Computer.Fail('wrong_job') end
    local user = Computer.InUse[computerId]
    if user and user ~= src then
        -- Utilisateur parti sans fermeture propre : on libère.
        if GetPlayerName(user) and Computer.Sessions[user] then return Computer.Fail('computer_busy') end
        Computer.InUse[computerId] = nil
    end

    -- Une seule session par joueur : l'ancienne est fermée.
    if Computer.Sessions[src] then Computer.CloseSession(src, nil, false) end

    -- Réservation immédiate (avant toute attente SQL) : un second joueur est refusé.
    local s = { computerId = computerId, identifier = identifier, ready = false }
    Computer.Sessions[src] = s
    Computer.InUse[computerId] = src

    local profile = Computer.EnsureProfile(src, identifier)
    local unread = profile and DB.CountUnread(profile.address) or 0
    -- Le joueur a pu partir ou rouvrir ailleurs pendant les requêtes.
    if Computer.Sessions[src] ~= s then return Computer.Fail('error') end
    if not profile then
        Computer.CloseSession(src, nil, false)
        return Computer.Fail('error')
    end
    s.address, s.name, s.wallpaper, s.ready = profile.address, profile.name, profile.wallpaper, true
    Computer.Log('open %s by %s (%s)', computerId, src, identifier)

    return {
        ok = true,
        boot = {
            computer   = computerId,
            version    = Computer.Version,
            lang       = Config.Locale,
            profile    = { name = profile.name, address = profile.address, wallpaper = profile.wallpaper },
            wallpapers = Config.Wallpapers,
            unread     = unread,
            limits     = Computer.Limits,
            categories = Computer.AdCategories,
            adPrice    = Config.Ads.Price,
            directory  = directoryBoot(),
            apps       = Computer.Apps.List(src),
        },
    }
end)

RegisterNetEvent('pop_computer:server:close', function()
    local src = source
    if Computer.CloseSession(src, nil, false) then Computer.Log('close by %s', src) end
end)

------------------------------------------------------------------------
-- Ordinateurs posés
------------------------------------------------------------------------

local function placedItem(p, identifier)
    return { id = 'p' .. p.id, x = p.x, y = p.y, z = p.z, h = p.h, mine = identifier ~= nil and p.owner == identifier }
end

Callback.Register('pop_computer:getPlaced', function(src)
    if not waitReady() then return Computer.Fail('error') end
    local identifier = Bridge.GetIdentifier(src)
    local items = {}
    for _, p in pairs(Computer.Placed) do items[#items + 1] = placedItem(p, identifier) end
    -- admin et mine : affichage seulement, le serveur revérifie au ramassage.
    return { ok = true, admin = Bridge.IsAdmin(src), items = items }
end)

local function itemEnabled()
    return Config.Placeable.Enabled == true and Bridge.Inventory ~= 'none'
end

local function finite(v)
    return type(v) == 'number' and v == v and v > -100000 and v < 100000
end

local function tooClose(pos)
    for _, c in ipairs(Config.Computers) do
        if c.coords and #(pos - vector3(c.coords.x, c.coords.y, c.coords.z)) < MIN_SPACING then return true end
    end
    for _, p in pairs(Computer.Placed) do
        if #(pos - vector3(p.x, p.y, p.z)) < MIN_SPACING then return true end
    end
    return false
end

-- Pose (objet ou admin). Renvoie { ok, id } ou un échec.
local function place(src, data)
    if not Computer.Ready then return Computer.Fail('error') end
    local pending = pendingPlace[src]
    if not pending or os.time() - pending.at > PLACE_WINDOW then
        pendingPlace[src] = nil
        return Computer.Fail('place_invalid')
    end
    local admin = pending.mode == 'admin'
    if admin then
        if not Bridge.IsAdmin(src) then return Computer.Fail('no_permission') end
    elseif not itemEnabled() then
        return Computer.Fail('place_invalid')
    end

    if type(data) ~= 'table' or not finite(data.x) or not finite(data.y) or not finite(data.z) or not finite(data.h) then
        return Computer.Fail('place_invalid')
    end
    local x, y, z = data.x + 0.0, data.y + 0.0, data.z + 0.0
    local h = (data.h % 360.0 + 360.0) % 360.0
    if h >= 360.0 then h = 0.0 end
    local pos = vector3(x, y, z)
    if Bridge.IsDead(src) or not Bridge.IsNear(src, pos, PLACE_REACH) then return Computer.Fail('place_invalid') end
    if tooClose(pos) then return Computer.Fail('place_too_close') end

    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return Computer.Fail('error') end
    local owner = admin and ADMIN_OWNER or identifier

    local lockKey = 'place:' .. identifier
    if not Computer.Lock(lockKey) then return Computer.Fail('busy') end
    local ok, res = pcall(function()
        local item = Config.Placeable.Item
        if not admin then
            local max = Config.Placeable.MaxPerPlayer
            if DB.CountPlaced(identifier) >= max then return Computer.Fail('place_limit', max) end
            if not Bridge.HasItem(src, item) then return Computer.Fail('missing_item', item) end
            -- Objet retiré AVANT l'insertion ; rendu si l'insertion échoue.
            if not Bridge.RemoveItem(src, item, 1) then return Computer.Fail('missing_item', item) end
        end
        local id = math.tointeger(DB.InsertPlaced(owner, x, y, z, h))
        if not id then
            if not admin and not Bridge.AddItem(src, item, 1) then
                Computer.Log('place: insert failed and item NOT returned to %s (%s)', src, identifier)
            end
            return Computer.Fail('error')
        end
        local p = { id = id, owner = owner, x = x, y = y, z = z, h = h }
        Computer.Placed[id] = p
        pendingPlace[src] = nil
        TriggerClientEvent('pop_computer:client:placed', -1, placedItem(p, nil))
        if not admin then TriggerClientEvent('pop_computer:client:placed', src, placedItem(p, identifier)) end
        Computer.Log('placed p%d by %s (%s)%s at %.2f %.2f %.2f', id, src, identifier, admin and ' [admin]' or '', x, y, z)
        return { ok = true, id = 'p' .. id }
    end)
    Computer.Unlock(lockKey)
    if not ok then
        print(('[%s] place error: %s'):format(GetCurrentResourceName(), tostring(res)))
        return Computer.Fail('error')
    end
    return res
end

Callback.Register('pop_computer:place', place)

Callback.Register('pop_computer:pickup', function(src, computerId)
    if not Computer.Ready then return Computer.Fail('error') end
    if type(computerId) ~= 'string' or not computerId:match('^p%d+$') then return Computer.Fail('computer_not_found') end
    local comp = Computer.GetComputer(computerId)
    if not comp then return Computer.Fail('computer_not_found') end
    local p = comp.placed
    local identifier = Bridge.GetIdentifier(src)
    if not identifier then return Computer.Fail('error') end
    local isAdmin = Bridge.IsAdmin(src)
    if p.owner ~= identifier and not isAdmin then return Computer.Fail('no_permission') end
    if Bridge.IsDead(src) or not Bridge.IsNear(src, comp.coords, Config.InteractDistance + 1.0) then return Computer.Fail('too_far') end

    local lockKey = 'pickup:' .. computerId
    if not Computer.Lock(lockKey) then return Computer.Fail('busy') end
    local ok, res = pcall(function()
        if Computer.Placed[p.id] ~= p then return Computer.Fail('computer_not_found') end
        -- NOTE: un ordinateur posé par commande admin ne rend pas d'objet (aucun objet n'a été retiré).
        local item = Config.Placeable.Item
        local giveItem = p.owner ~= ADMIN_OWNER and itemEnabled()
        if giveItem and not Bridge.CanCarry(src, item, 1) then return Computer.Fail('inventory_full') end
        if DB.DeletePlaced(p.id) < 1 then return Computer.Fail('error') end
        Computer.Placed[p.id] = nil

        local user = Computer.InUse[computerId]
        if user then Computer.CloseSession(user, 'computer_closed', true) end
        TriggerClientEvent('pop_computer:client:removed', -1, computerId)

        if giveItem and not Bridge.AddItem(src, item, 1) then
            Computer.Log('pickup %s: item NOT given to %s (%s)', computerId, src, identifier)
        end
        Computer.Log('pickup %s by %s (%s)%s', computerId, src, identifier, p.owner ~= identifier and ' [admin]' or '')
        return { ok = true }
    end)
    Computer.Unlock(lockKey)
    if not ok then
        print(('[%s] pickup error: %s'):format(GetCurrentResourceName(), tostring(res)))
        return Computer.Fail('error')
    end
    return res
end)

------------------------------------------------------------------------
-- Objet utilisable et commande admin
------------------------------------------------------------------------

local function startPlacement(src, mode)
    pendingPlace[src] = { mode = mode, at = os.time() }
    TriggerClientEvent('pop_computer:client:startPlacement', src, mode == 'admin')
end

if itemEnabled() then
    Bridge.RegisterUsableItem(Config.Placeable.Item, function(src)
        src = tonumber(src)
        if not src or not Computer.Ready then return end
        if Computer.Sessions[src] then return end
        local item = Config.Placeable.Item
        if not Bridge.HasItem(src, item) then
            return Bridge.Notify(src, L('missing_item', item), 'error')
        end
        local identifier = Bridge.GetIdentifier(src)
        if not identifier then return end
        local max = Config.Placeable.MaxPerPlayer
        if DB.CountPlaced(identifier) >= max then
            return Bridge.Notify(src, L('place_limit', max), 'error')
        end
        startPlacement(src, 'item')
    end)
end

-- Commande admin : pose sans objet ni quota (propriétaire '__admin'). Déclarée côté serveur uniquement.
RegisterCommand('pop_computer_place', function(src)
    src = tonumber(src)
    if not src or src <= 0 then return end
    if not Bridge.IsAdmin(src) then
        return Bridge.Notify(src, L('no_permission'), 'error')
    end
    if not Computer.Ready then return Bridge.Notify(src, L('error'), 'error') end
    Computer.Log('admin placement started by %s', src)
    startPlacement(src, 'admin')
end, false)

------------------------------------------------------------------------
-- Joueurs
------------------------------------------------------------------------

local function forget(src, notify)
    Computer.CloseSession(src, nil, notify)
    pendingPlace[src] = nil
    Computer.ForgetRate(src)
end

Bridge.OnPlayerUnloaded(function(src) forget(src, true) end)
Bridge.OnPlayerDropped(function(src) forget(src, false) end)
