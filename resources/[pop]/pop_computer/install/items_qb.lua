-- pop_computer : objet pour QBCore / Qbox (item for QBCore / Qbox).
-- Copiez la ligne ci-dessous (sans le `return {` ni la dernière accolade) dans qb-core/shared/items.lua (QBShared.Items).
-- Copy the line below (without `return {` and the last brace) into qb-core/shared/items.lua (QBShared.Items).
-- Le nom doit rester égal à Config.Placeable.Item (config.lua). Le label peut être traduit.
-- Image : copier install/images/pop_computer.png dans qb-inventory/html/images/.

return {
    pop_computer = { name = 'pop_computer', label = 'Computer', weight = 2000, type = 'item', image = 'pop_computer.png', unique = true, useable = true, shouldClose = true, description = 'POP OS' },
}
