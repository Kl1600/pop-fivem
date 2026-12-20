-- Photos : capture demandée par le serveur (screencapture, sinon screenshot-basic), galerie du personnage.
-- Aucune URL ni clé côté client. Avec `crop`, la capture brute est rendue à l'interface avec un jeton à usage unique
-- (30 s, lié au joueur) ; l'interface recadre puis enregistre par photos:save. Même contrat que pop_tablet:photos:*.

Phone = Phone or {}
Phone.Photos = {}
local Ph = Phone.Photos
local S = PhoneShared
local Lim = S.Limits

local WAIT_MS = 7000
local TOKEN_TTL = 30
local MAX_TOKENS = 2
local KINDS = { photo = true, portrait = true }

local pending = {} -- [src] = { { token, identifier, exp }, ... }

local function started(name) return GetResourceState(name) == 'started' end

local function newToken()
    local chars, t = 'abcdefghijklmnopqrstuvwxyz0123456789', {}
    for i = 1, 24 do
        local k = math.random(#chars)
        t[i] = chars:sub(k, k)
    end
    return table.concat(t)
end

--- Demande la capture au capteur disponible ; attente bornée à 7 s. Renvoie la data URI ou nil.
local function capture(src, crop)
    local p = promise.new()
    if started('screencapture') then
        local opts = crop and { encoding = 'webp', maxWidth = 1280, maxHeight = 720 } or { encoding = 'webp', maxWidth = 960 }
        local ok = pcall(function() exports.screencapture:serverCapture(src, opts, function(img) p:resolve(img) end) end)
        if not ok then return nil end
    elseif started('screenshot-basic') then
        local ok = pcall(function()
            exports['screenshot-basic']:requestClientScreenshot(src, { encoding = 'jpg', quality = 0.7 }, function(e, data)
                p:resolve(not e and data or nil)
            end)
        end)
        if not ok then return nil end
    else
        return nil
    end
    SetTimeout(WAIT_MS, function() p:resolve(nil) end)
    return Citizen.Await(p)
end

--- pop_phone:photos:capture { kind?, crop? }
function Ph.Capture(src, data)
    local u, err = Phone.Guard(src, { name = 'photoCapture', rate = 1, window = 3, payload = data, maxBytes = 384 })
    if not u then return Phone.Fail(err) end
    local kind, crop = 'photo', nil
    if type(data) == 'table' then
        if data.kind ~= nil then
            if type(data.kind) ~= 'string' or not KINDS[data.kind] then return Phone.Fail('err_payload') end
            kind = data.kind
        end
        if data.crop ~= nil then
            crop = S.CropValid(data.crop)
            if not crop then return Phone.Fail('err_payload') end
        end
    elseif data ~= nil then
        return Phone.Fail('err_payload')
    end
    if not Phone.Settings.CameraReady() then return Phone.Fail('err_unavailable') end
    if Phone.DB.CountPhotos(u.identifier) >= Config.MaxPhotos then return Phone.Fail('err_photos_full') end
    local img = capture(src, crop)
    if type(img) ~= 'string' or img == '' then return Phone.Fail('err_unavailable') end
    if #img > (crop and Lim.photoRaw or Lim.photo) then return Phone.Fail('err_too_large') end
    if not S.ImageValid(img) then return Phone.Fail('err_unavailable') end
    -- Le joueur peut avoir perdu l'objet ou changé de personnage pendant l'attente.
    local now = Phone.Numbers.Get(src)
    if not now or now.identifier ~= u.identifier or not Phone.Carries(src) then return Phone.Fail('err_no_item') end
    if crop then
        local token, t = newToken(), os.time()
        local list = {}
        for _, tk in ipairs(pending[src] or {}) do if t <= tk.exp then list[#list + 1] = tk end end
        if #list >= MAX_TOKENS then table.remove(list, 1) end
        list[#list + 1] = { token = token, identifier = u.identifier, exp = t + TOKEN_TTL }
        pending[src] = list
        return { ok = true, token = token, img = img, crop = crop, kind = kind }
    end
    if Phone.DB.CountPhotos(u.identifier) >= Config.MaxPhotos then return Phone.Fail('err_photos_full') end
    local id = Phone.DB.InsertPhoto(u.identifier, img, os.time())
    if not id then return Phone.Fail('err_db') end
    return { ok = true, id = id }
end

--- pop_phone:photos:save { token, img } : image recadrée par l'interface.
function Ph.Save(src, data)
    local u, err = Phone.Guard(src, { name = 'photoSave', rate = 2, payload = data, maxBytes = Lim.photo + 512 })
    if not u then return Phone.Fail(err) end
    if type(data) ~= 'table' or type(data.token) ~= 'string' or type(data.img) ~= 'string' then return Phone.Fail('err_payload') end
    local list, tk, at = pending[src] or {}, nil, nil
    for i, x in ipairs(list) do if x.token == data.token then tk, at = x, i break end end
    if not tk then return Phone.Fail('err_payload') end
    table.remove(list, at)
    if os.time() > tk.exp or tk.identifier ~= u.identifier then return Phone.Fail('err_payload') end
    if #data.img > Lim.photo then return Phone.Fail('err_too_large') end
    if not S.ImageValid(data.img) then return Phone.Fail('err_payload') end
    if Phone.DB.CountPhotos(u.identifier) >= Config.MaxPhotos then return Phone.Fail('err_photos_full') end
    local id = Phone.DB.InsertPhoto(u.identifier, data.img, os.time())
    if not id then return Phone.Fail('err_db') end
    return { ok = true, id = id }
end

--- pop_phone:photos:list { scope? = 'all' | 'fav', offset? } : 30 vignettes par page.
function Ph.List(src, data)
    local u, err = Phone.Guard(src, { name = 'photoList', rate = 6, payload = data, maxBytes = 128 })
    if not u then return Phone.Fail(err) end
    data = type(data) == 'table' and data or {}
    local scope = data.scope == nil and 'all' or data.scope
    if scope ~= 'all' and scope ~= 'fav' then return Phone.Fail('err_payload') end
    local offset = data.offset == nil and 0 or S.Int(data.offset, 0, 100000)
    if not offset then return Phone.Fail('err_payload') end
    local rows, counts = Phone.DB.ListPhotos(u.identifier, scope == 'fav', offset, offset == 0)
    local items = {}
    for i = 1, math.min(#rows, Lim.page) do
        local r = rows[i]
        items[#items + 1] = { id = tonumber(r.id), fav = r.favorite == 1 or r.favorite == true, taken = tonumber(r.taken_at), thumb = r.thumb }
    end
    local res = { ok = true, items = items, more = #rows > Lim.page }
    if counts then res.counts = { all = counts.all, fav = counts.fav, total = counts.all, trash = 0 } end
    return res
end

local function idOf(data)
    if type(data) == 'table' then return S.Int(data.id, 1, S.BIG) end
    return S.Int(data, 1, S.BIG)
end

--- pop_phone:photos:get id
function Ph.Get(src, id)
    local u, err = Phone.Guard(src, { name = 'photoGet', rate = 10, payload = id, maxBytes = 64 })
    if not u then return Phone.Fail(err) end
    local pid = idOf(id)
    if not pid then return Phone.Fail('err_payload') end
    local r = Phone.DB.GetPhoto(u.identifier, pid)
    if not r then return Phone.Fail('err_not_found') end
    return { ok = true, photo = { id = tonumber(r.id), data = r.data, fav = r.favorite == 1 or r.favorite == true, taken = tonumber(r.taken_at),
        kind = 'photo', rating = 0, fx = 'none', albums = {}, deleted = false } }
end

--- pop_phone:photos:delete id : suppression définitive ; le fond d'écran revient au premier fond s'il s'agissait de cette photo.
function Ph.Delete(src, id)
    local u, err = Phone.Guard(src, { name = 'photoDelete', rate = 5, payload = id, maxBytes = 64 })
    if not u then return Phone.Fail(err) end
    local pid = idOf(id)
    if not pid then return Phone.Fail('err_payload') end
    if not Phone.DB.DeletePhoto(u.identifier, pid) then return Phone.Fail('err_not_found') end
    local wallReset = false
    if u.settings.wall == 'photo:' .. pid then
        u.settings.wall = Config.Wallpapers[1]
        Phone.DB.SetSettings(u.identifier, u.settings)
        wallReset = true
    end
    return { ok = true, permanent = true, wallReset = wallReset }
end

--- pop_phone:photos:favorite id | { id, on? }
function Ph.Favorite(src, data)
    local u, err = Phone.Guard(src, { name = 'photoFav', rate = 6, payload = data, maxBytes = 64 })
    if not u then return Phone.Fail(err) end
    local pid = idOf(data)
    if not pid then return Phone.Fail('err_payload') end
    local on = type(data) == 'table' and data.on or nil
    if on ~= nil and type(on) ~= 'boolean' then return Phone.Fail('err_payload') end
    local fav = Phone.DB.SetFavorite(u.identifier, pid, on)
    if fav == nil then return Phone.Fail('err_not_found') end
    return { ok = true, fav = fav }
end

--- pop_phone:photos:thumb { id, data } : vignette faite par l'interface (24 Ko au plus).
function Ph.Thumb(src, data)
    local u, err = Phone.Guard(src, { name = 'photoThumb', rate = 20, payload = data, maxBytes = Lim.thumb + 256 })
    if not u then return Phone.Fail(err) end
    if type(data) ~= 'table' then return Phone.Fail('err_payload') end
    local pid = S.Int(data.id, 1, S.BIG)
    if not pid or not S.ImageValid(data.data) or #data.data > Lim.thumb then return Phone.Fail('err_payload') end
    if not Phone.DB.SetThumb(u.identifier, pid, data.data) and not Phone.DB.PhotoOwned(u.identifier, pid) then return Phone.Fail('err_not_found') end
    return { ok = true }
end

function Ph.Forget(src) pending[src] = nil end

Callback.Register('pop_phone:photos:capture', function(src, data) return Ph.Capture(src, data) end)
Callback.Register('pop_phone:photos:save', function(src, data) return Ph.Save(src, data) end)
Callback.Register('pop_phone:photos:list', function(src, data) return Ph.List(src, data) end)
Callback.Register('pop_phone:photos:get', function(src, id) return Ph.Get(src, id) end)
Callback.Register('pop_phone:photos:delete', function(src, id) return Ph.Delete(src, id) end)
Callback.Register('pop_phone:photos:favorite', function(src, data) return Ph.Favorite(src, data) end)
Callback.Register('pop_phone:photos:thumb', function(src, data) return Ph.Thumb(src, data) end)
