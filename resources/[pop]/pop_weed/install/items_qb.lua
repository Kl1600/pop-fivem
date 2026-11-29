-- pop_weed : items for QBCore / Qbox (objets pour QBCore / Qbox).
-- Copy the lines below (without `return {` and the last brace) into qb-core/shared/items.lua.
-- Images: copy install/images/*.webp into qb-inventory/html/images/.

return {
    pot        = { name = 'pot',        label = 'Flower pot',    weight = 1000, type = 'item', image = 'pot.webp',        unique = false, useable = true,  shouldClose = true, description = 'Plant a cannabis seed' },
    grainecana = { name = 'grainecana', label = 'Cannabis seed', weight = 100,  type = 'item', image = 'grainecana.webp', unique = false, useable = false, shouldClose = true, description = '' },
    weed       = { name = 'weed',       label = 'Weed',          weight = 300,  type = 'item', image = 'weed.webp',       unique = false, useable = false, shouldClose = true, description = '' },
    bouteille  = { name = 'bouteille',  label = 'Water bottle',  weight = 600,  type = 'item', image = 'bouteille.webp',  unique = false, useable = true,  shouldClose = true, description = 'Water a plant' },
}
