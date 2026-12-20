-- Contacts du personnage : nom, numéro, note, favori. 200 au plus. Mêmes réponses que pop_tablet:contacts:*.

Phone = Phone or {}
Phone.Contacts = {}
local Ct = Phone.Contacts
local S = PhoneShared
local Lim = S.Limits

--- pop_phone:contacts:list : triés par nom.
function Ct.List(src)
    local u, err = Phone.Guard(src, { name = 'conList', rate = 3 })
    if not u then return Phone.Fail(err) end
    local items = {}
    for _, r in ipairs(Phone.DB.Contacts(u.identifier)) do
        items[#items + 1] = { id = tonumber(r.id), name = r.name, phone = r.number, mail = '', addr = '', notes = r.note or '', grp = '',
            fav = r.favorite == 1 or r.favorite == true }
    end
    return { ok = true, items = items }
end

--- Valide une fiche : renvoie { name, number, note, fav } ou nil + erreur. `mail`, `addr`, `grp` sont ignorés.
function Ct.Clean(data)
    if type(data) ~= 'table' then return nil, 'err_payload' end
    local ok, err = S.Text(data.name, 1, Lim.contactName, false)
    if not ok then return nil, err end
    local number = data.phone == nil and '' or data.phone
    if number ~= '' and not S.NumberValid(number) then return nil, 'err_payload' end
    local note = data.notes == nil and '' or data.notes
    if note ~= '' then
        local nok, nerr = S.Text(note, 0, Lim.contactNote, true)
        if not nok then return nil, nerr end
    end
    if data.fav ~= nil and type(data.fav) ~= 'boolean' then return nil, 'err_payload' end
    return { name = data.name, number = number, note = note, fav = data.fav == true }
end

--- pop_phone:contacts:save { id?, name, phone, notes?, fav? }
function Ct.Save(src, data)
    local u, err = Phone.Guard(src, { name = 'conSave', rate = 3, payload = data, maxBytes = 1024 })
    if not u then return Phone.Fail(err) end
    local c, cerr = Ct.Clean(data)
    if not c then return Phone.Fail(cerr) end
    if data.id ~= nil then
        local id = S.Int(data.id, 1, S.BIG)
        if not id then return Phone.Fail('err_payload') end
        if not Phone.DB.UpdateContact(u.identifier, id, c) and not Phone.DB.ContactExists(u.identifier, id) then
            return Phone.Fail('err_not_found')
        end
        return { ok = true, id = id }
    end
    if Phone.DB.CountContacts(u.identifier) >= Lim.contacts then return Phone.Fail('err_limit') end
    local id = Phone.DB.InsertContact(u.identifier, c)
    if not id then return Phone.Fail('err_db') end
    return { ok = true, id = id }
end

--- pop_phone:contacts:delete id
function Ct.Delete(src, id)
    local u, err = Phone.Guard(src, { name = 'conSave', rate = 3, payload = id, maxBytes = 64 })
    if not u then return Phone.Fail(err) end
    local cid = S.Int(id, 1, S.BIG)
    if not cid then return Phone.Fail('err_payload') end
    if not Phone.DB.DeleteContact(u.identifier, cid) then return Phone.Fail('err_not_found') end
    return { ok = true }
end

Callback.Register('pop_phone:contacts:list', function(src) return Ct.List(src) end)
Callback.Register('pop_phone:contacts:save', function(src, data) return Ct.Save(src, data) end)
Callback.Register('pop_phone:contacts:delete', function(src, id) return Ct.Delete(src, id) end)
