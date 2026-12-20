-- Tests Lua autonomes de pop_phone (sans FiveM) : lua5.4 tests/run.lua, depuis resources/[pop]/pop_phone.
-- Les natives, Bridge et la base sont remplacés par de petits faux ; la logique testée est le vrai code.

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then passed = passed + 1 else
        failed = failed + 1
        print('ECHEC ' .. name .. (detail ~= nil and (' : ' .. tostring(detail)) or ''))
    end
end
local function section(name) print('-- ' .. name) end
local function def(k, v) rawset(_G, k, v) end

------------------------------------------------------------------------
-- Faux environnement
------------------------------------------------------------------------
local function enc(v)
    local t = type(v)
    if t == 'table' then
        local parts = {}
        for k, x in pairs(v) do parts[#parts + 1] = '"' .. tostring(k) .. '":' .. enc(x) end
        table.sort(parts)
        return '{' .. table.concat(parts, ',') .. '}'
    elseif t == 'string' then return '"' .. v .. '"' end
    return tostring(v)
end
def('json', { encode = enc, decode = function() return {} end })
def('vec3', function(x, y, z) return { x = x, y = y, z = z } end)
def('GetCurrentResourceName', function() return 'pop_phone' end)
local states = {}
def('GetResourceState', function(n) return states[n] or 'missing' end)
local sent = {}
def('TriggerClientEvent', function(name, src, data) sent[#sent + 1] = { name = name, src = src, data = data } end)
def('TriggerEvent', function() end)
def('SetTimeout', function() end)
def('GetPlayerName', function() return 'x' end)
local exported = {}
def('exports', setmetatable({}, { __call = function(_, n, fn) exported[n] = fn end }))
local invoking = 'pop_tablet'
def('GetInvokingResource', function() return invoking end)
local registered = {}
Callback = { Register = function(name, fn) registered[name] = fn end }

dofile('config.lua')
dofile('shared/locale.lua')
dofile('shared/phone.lua')
for _, lang in ipairs({ 'en', 'fr', 'es', 'de', 'ar' }) do dofile('locales/' .. lang .. '.lua') end

-- Bridge factice : joueurs 1 et 2 chargés.
local dead, items, money = {}, { [1] = true, [2] = true }, { [1] = 1000, [2] = 0 }
Bridge = {
    Framework = 'esx', Inventory = 'ox_inventory',
    GetPlayer = function(src) return (src == 1 or src == 2) and { source = src } or nil end,
    GetIdentifier = function(src) return src and ('char:' .. src) or nil end,
    HasItem = function(src) return items[src] == true end,
    IsDead = function(src) return dead[src] == true end,
    GetCoords = function() return { x = 12.34, y = -56.78, z = 30 } end,
    Notify = function() end,
    GetMoney = function(src) return money[src] or 0 end,
    RemoveMoney = function(src, _, n) if (money[src] or 0) < n then return false end money[src] = money[src] - n return true end,
    AddMoney = function(src, _, n) money[src] = (money[src] or 0) + n return true end,
    GetPlayers = function() return { 1, 2 } end,
    HasJob = function() return false end,
    GetJob = function() return { onDuty = true } end,
    OnPlayerDropped = function() end, OnPlayerUnloaded = function() end, OnPlayerLoaded = function() end,
}

-- Base factice (mémoire).
local numbers, users, msgs, contacts, photos = {}, {}, {}, {}, {}
local seq = 0
local function nextId() seq = seq + 1 return seq end
for _, f in ipairs({ 'db', 'numbers', 'guard', 'settings', 'messages', 'calls', 'contacts', 'photos', 'bank', 'services', 'api' }) do
    dofile('server/' .. f .. '.lua')
end
local DB = Phone.DB
DB.TabletHas = function() return false end
DB.ClaimNumber = function(n, id) if numbers[n] then return false end numbers[n] = { kind = 'phone', owner = id } return true end
DB.NumberOfOwner = function(id) for n, r in pairs(numbers) do if r.owner == id and r.kind == 'phone' then return n end end return nil end
DB.CreateUser = function(id, number, settings) users[id] = { identifier = id, number = number, settings = nil, blocked = '[]', seen_calls = 0, s = settings } return true end
DB.GetUser = function(id) return users[id] end
DB.TouchUser = function() end
DB.SetSettings = function() end
DB.SetBlocked = function(id, b) users[id].blockedList = b end
DB.Lookup = function(n)
    local r = numbers[n]
    if not r then return nil end
    local u = users[r.owner]
    return { kind = r.kind, identifier = u and u.identifier, blocked = nil }
end
DB.NumberExists = function(n) return numbers[n] ~= nil end
DB.ContactName = function() return nil end
DB.InsertMessage = function(from, to, body, kind, ref) local id = nextId() msgs[#msgs + 1] = { id = id, from = from, to = to, body = body, kind = kind, ref = ref } return id end
DB.PhotoOwned = function(id, pid) return photos[pid] == id end
DB.CountContacts = function(id) local n = 0 for _, c in pairs(contacts) do if c.owner == id then n = n + 1 end end return n end
DB.InsertContact = function(id, c) local cid = nextId() contacts[cid] = { owner = id, c = c } return cid end
DB.InsertTransfer = function() return nextId() end

local S = PhoneShared

------------------------------------------------------------------------
section('NumberValid et génération')
------------------------------------------------------------------------
check('format valide', S.NumberValid('555-0142'))
check('refus longueur', not S.NumberValid('55-0142') and not S.NumberValid('555-01423'))
check('refus lettres et tiret', not S.NumberValid('55a-0142') and not S.NumberValid('5550-142') and not S.NumberValid(5550142))
check('autre format', S.NumberValid('(12) 345', '(##) ###') and not S.NumberValid('(12)-345', '(##) ###'))
do
    local seen, dup, bad = {}, 0, 0
    for _ = 1, 3000 do
        local n = Phone.Numbers.Generate('###-####', function() return false end, function(x) if seen[x] then return false end seen[x] = true return true end)
        if not n then dup = dup + 1 elseif not S.NumberValid(n) then bad = bad + 1 end
    end
    check('3000 numéros, format correct', bad == 0, bad)
    local tries = 0
    check('5 essais puis nil', Phone.Numbers.Generate('###-####', function() tries = tries + 1 return true end, function() return true end) == nil and tries == 5)
    local claims = 0
    local n = Phone.Numbers.Generate('###-####', function() return false end, function() claims = claims + 1 return claims >= 3 end)
    check('collision dans pop_numbers : nouveau tirage', n ~= nil and claims == 3)
    local tabletTaken = 0
    n = Phone.Numbers.Generate('###-####', function() tabletTaken = tabletTaken + 1 return tabletTaken == 1 end, function() return true end)
    check('numéro pris par une tablette : écarté', n ~= nil and tabletTaken == 2)
end

------------------------------------------------------------------------
section('Validation des charges')
------------------------------------------------------------------------
check('texte ok', S.Text('Salut !', 1, 500, true))
check('texte vide refusé', not S.Text('', 1, 500, true) and not S.Text('   ', 1, 500, true))
check('texte trop long', select(2, S.Text(string.rep('a', 501), 1, 500, true)) == 'err_too_large')
check('UTF-8 compté en caractères', S.Text(string.rep('é', 500), 1, 500, true))
check('UTF-8 invalide refusé', not S.Text('\xff\xfe', 1, 500, true))
check('contrôle refusé', not S.Text('a\tb', 1, 500, true) and not S.Text('a\0b', 1, 500, true))
check('saut de ligne : SMS seulement', S.Text('a\nb', 1, 500, true) and not S.Text('a\nb', 1, 60, false))
check('Int', S.Int(3, 1, 5) == 3 and S.Int(3.0, 1, 5) == 3 and not S.Int(3.5, 1, 5) and not S.Int('3', 1, 5) and not S.Int(0 / 0, 1, 5) and not S.Int(6, 1, 5))
check('nom de script', S.SysNameValid('Garage 24') and not S.SysNameValid('') and not S.SysNameValid(string.rep('a', 21)) and not S.SysNameValid('a<b'))
check('image', S.ImageValid('data:image/webp;base64,AAAA') and S.ImageValid('data:image/jpeg;base64,AA==')
    and not S.ImageValid('data:image/svg+xml;base64,AA') and not S.ImageValid('data:image/png;base64,<x>'))
check('recadrage', S.CropValid({ x = 0.1, y = 0.1, w = 0.5, h = 0.5 }) ~= nil and S.CropValid({ x = 0.6, y = 0, w = 0.5, h = 0.5 }) == nil
    and S.CropValid({ x = 0, y = 0, w = 0.04, h = 0.5 }) == nil and S.CropValid({ x = 0 / 0, y = 0, w = 0.5, h = 0.5 }) == nil)
check('position', S.LocRefValid('12.3,-56.8') and not S.LocRefValid('a,b') and not S.LocRefValid('99999,1'))
check('aperçu 80 caractères (UTF-8)', utf8.len(S.Preview('text', string.rep('é', 100))) == 80 and S.Preview('photo', 'x', 'Photo') == 'Photo')

------------------------------------------------------------------------
section('Montants')
------------------------------------------------------------------------
check('format 1 234 567 $', S.FormatMoney(1234567, '$') == '1 234 567 $', S.FormatMoney(1234567, '$'))
check('format 500 €', S.FormatMoney(500, '€') == '500 €')
check('format 1 000', S.FormatMoney(1000, '$') == '1 000 $')

------------------------------------------------------------------------
section('Réglages')
------------------------------------------------------------------------
do
    local d = Phone.Numbers.CleanSettings({})
    check('défauts', d.wall == 'pop-1.webp' and d.ring == 'ring-1.ogg' and d.vol == 70 and d.silent == false and d.dark == true)
    local c = Phone.Numbers.CleanSettings({ wall = 'x.webp', ring = 'ring-2.ogg', vol = 300, dark = false, silent = true })
    check('nettoyage', c.wall == 'pop-1.webp' and c.ring == 'ring-2.ogg' and c.vol == 70 and c.dark == false and c.silent == true)
    check('fond photo gardé', Phone.Numbers.CleanSettings({ wall = 'photo:12' }).wall == 'photo:12')
end

------------------------------------------------------------------------
section('Relais : liste blanche = callbacks enregistrés')
------------------------------------------------------------------------
do
    local missing, extra = {}, {}
    for name in pairs(S.Relay) do if not registered['pop_phone:' .. name] then missing[#missing + 1] = name end end
    for name in pairs(registered) do
        local short = name:gsub('^pop_phone:', '')
        if short ~= 'open' and not S.Relay[short] then extra[#extra + 1] = short end
    end
    check('chaque nom relayé a son callback', #missing == 0, table.concat(missing, ' '))
    check('aucun callback hors liste (sauf open)', #extra == 0, table.concat(extra, ' '))
end

------------------------------------------------------------------------
section('Garde, SMS, contacts, banque')
------------------------------------------------------------------------
do
    local u1 = Phone.Numbers.Load(1)
    local u2 = Phone.Numbers.Load(2)
    check('chargement : numéros attribués', u1 and u2 and S.NumberValid(u1.number) and u1.number ~= u2.number)
    check('cache numéro -> source', Phone.Numbers.SourceOf(u2.number) == 2)
    local r = registered['pop_phone:messages:send'](1, { to = u2.number, body = 'Salut' })
    check('SMS envoyé', r.ok and r.msg and r.msg.body == 'Salut' and r.msg.me == true, r.err)
    check('push au destinataire', sent[#sent] and sent[#sent].name == 'pop_phone:client:message' and sent[#sent].src == 2 and sent[#sent].data.body == 'Salut')
    Phone.Limits.Forget(1)
    r = registered['pop_phone:messages:send'](1, { to = u1.number, body = 'moi' })
    check('soi-même refusé', r.err == 'err_self')
    Phone.Limits.Forget(1)
    r = registered['pop_phone:messages:send'](1, { to = '555-9999', body = 'x' })
    check('numéro inconnu', r.err == 'err_not_found' or (numbers['555-9999'] ~= nil))
    Phone.Limits.Forget(1)
    r = registered['pop_phone:messages:send'](1, { to = u2.number, body = string.rep('a', 501) })
    check('trop long refusé', not r.ok)
    Phone.Limits.Forget(1)
    r = registered['pop_phone:messages:send'](1, { to = u2.number, kind = 'photo', ref = 999 })
    check('photo d\'un autre refusée', r.err == 'err_not_found')
    items[1] = false
    r = registered['pop_phone:messages:threads'](1)
    check('sans objet : err_no_item', r.err == 'err_no_item')
    items[1] = true
    dead[1] = true
    r = registered['pop_phone:contacts:list'](1)
    check('mort : err_dead', r.err == 'err_dead')
    dead[1] = false
    check('fiche contact valide', Phone.Contacts.Clean({ name = 'Mia', phone = '555-0101', notes = '', fav = true }) ~= nil)
    check('fiche : numéro invalide', Phone.Contacts.Clean({ name = 'Mia', phone = '5550101' }) == nil)
    check('fiche : nom vide', Phone.Contacts.Clean({ name = '', phone = '' }) == nil)
    r = registered['pop_phone:contacts:save'](2, { name = 'Mia', phone = '555-0101' })
    check('contact enregistré', r.ok and r.id ~= nil, r.err)

    states.pop_bank = 'started'
    r = registered['pop_phone:bank:transfer'](1, { to = u2.number, amount = 0 })
    check('montant 0 refusé', r.err == 'err_amount')
    Phone.Limits.Forget(1)
    r = registered['pop_phone:bank:transfer'](1, { to = u2.number, amount = 2.5 })
    check('montant décimal refusé', r.err == 'err_amount')
    Phone.Limits.Forget(1)
    r = registered['pop_phone:bank:transfer'](1, { to = u2.number, amount = 300 })
    check('virement', r.ok and money[1] == 700 and money[2] == 300, r.err)
    r = registered['pop_phone:bank:transfer'](1, { to = u2.number, amount = 300 })
    check('1 virement / 5 s', r.err == 'err_rate')
    Phone.Limits.Forget(1)
    r = registered['pop_phone:bank:transfer'](1, { to = u2.number, amount = 5000 })
    check('solde insuffisant', r.err == 'not_enough_money' and money[1] == 700)
    states.pop_bank = nil
    Phone.Limits.Forget(1)
    r = registered['pop_phone:bank:get'](1)
    check('banque masquée sans pop_bank', r.err == 'err_unavailable')

    -- NetDeliver : seulement depuis pop_tablet, vers un numéro de téléphone.
    numbers['555-7000'] = { kind = 'tablet', owner = 'PT-X' }
    invoking = 'other_res'
    check('NetDeliver refuse une autre ressource', exported.NetDeliver({ from = '555-7000', to = u1.number, body = 'x' }) == false)
    invoking = 'pop_tablet'
    check('NetDeliver depuis pop_tablet', exported.NetDeliver({ from = '555-7000', to = u1.number, body = 'Depuis la tablette' }) == true)
    check('NetDeliver : photo refusée', exported.NetDeliver({ from = '555-7000', to = u1.number, kind = 'photo', ref = '1' }) == false)
    check('NetDeliver vers une tablette refusé', exported.NetDeliver({ from = u1.number, to = '555-7000', body = 'x' }) == false)
    check('SendMessage d\'un script', exported.SendMessage('Garage', u1.number, 'Ta voiture est prête.') == true and msgs[#msgs].ref == 'sys')
    check('SendMessage : nom invalide', exported.SendMessage('<b>', u1.number, 'x') == false)

    -- Blocage
    Phone.Limits.Forget(2)
    r = registered['pop_phone:messages:block'](2, { phone = u1.number, on = true })
    check('blocage', r.ok and r.blocked[1] == u1.number)
    Phone.Limits.Forget(1)
    r = registered['pop_phone:messages:send'](1, { to = u2.number, body = 'Encore moi' })
    check('bloqué : injoignable', r.err == 'err_unreachable')
end

------------------------------------------------------------------------
section('Limites par action')
------------------------------------------------------------------------
do
    local L1 = Phone.Limits
    check('1/s', L1.Allow(9, 'a', 1, 1, 100) and not L1.Allow(9, 'a', 1, 1, 100) and L1.Allow(9, 'a', 1, 1, 101))
    check('1 / 5 s', L1.Allow(9, 'b', 1, 5, 100) and not L1.Allow(9, 'b', 1, 5, 104) and L1.Allow(9, 'b', 1, 5, 105))
    check('3/s', L1.Allow(9, 'c', 3, 1, 1) and L1.Allow(9, 'c', 3, 1, 1) and L1.Allow(9, 'c', 3, 1, 1) and not L1.Allow(9, 'c', 3, 1, 1))
end

print(('%d réussis, %d échecs'):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
