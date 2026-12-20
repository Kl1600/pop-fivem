-- pop_computer : objet pour ox_inventory (item for ox_inventory).
-- Copiez l'entrée ci-dessous (sans le `return {` ni la dernière accolade) dans ox_inventory/data/items.lua.
-- Copy the entry below (without `return {` and the last brace) into ox_inventory/data/items.lua.
-- Le nom doit rester égal à Config.Placeable.Item (config.lua). Le label peut être traduit.
-- Utilisable : enregistré par le script (framework ou ox_inventory en standalone), rien d'autre à ajouter.
-- Image : copier install/images/pop_computer.png dans ox_inventory/web/images/.

return {
    ['pop_computer'] = {
        label = 'Computer',
        weight = 2000,
        stack = false,
        close = true,
        description = 'POP OS',
    },
}
