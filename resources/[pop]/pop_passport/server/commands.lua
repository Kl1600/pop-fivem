-- pop_passport : commande admin givepassport (ACE pop.admin ou groupe admin du framework),
-- utilisable depuis la console.

RegisterCommand('givepassport', function(src, args)
    if src ~= 0 and not Bridge.IsAdmin(src) then
        return Bridge.Notify(src, { icon = 'fas fa-passport', message = L('no_permission') })
    end
    -- Depuis la console, l'ID du joueur est obligatoire
    local target = tonumber(args[1]) or (src ~= 0 and src or nil)
    if not target or not GetPlayerName(target) then
        if src == 0 then return print(L('cmd_usage')) end
        return Bridge.Notify(src, { icon = 'fas fa-passport', message = L('cmd_usage') })
    end
    local pType = (args[2] == 'mx') and 'mx' or 'us'
    Passport.Issue(target, pType)
end, false)
