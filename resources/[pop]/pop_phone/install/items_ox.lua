-- ox_inventory : à copier dans ox_inventory/data/items.lua (copy into ox_inventory/data/items.lua)
-- Images : install/images/phone.webp vers ox_inventory/web/images/
-- pop_phone enregistre l'objet utilisable au démarrage (Bridge.RegisterUsableItem) : rien d'autre à faire.
return {
    ['phone'] = { label = 'Phone', weight = 190, stack = false, close = true, description = 'POP OS' },
}
