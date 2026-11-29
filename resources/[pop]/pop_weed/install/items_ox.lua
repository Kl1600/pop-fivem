-- pop_weed : items for ox_inventory (objets pour ox_inventory).
-- Copy the entries below (without `return {` and the last brace) into ox_inventory/data/items.lua.
-- 'pot' and 'bouteille' are made usable by pop_weed itself (Bridge.RegisterUsableItem).
-- Images: copy install/images/*.webp into ox_inventory/web/images/.

return {
    ['pot']        = { label = 'Flower pot',    weight = 1000, stack = true, close = true, description = 'Plant a cannabis seed' },
    ['grainecana'] = { label = 'Cannabis seed', weight = 100,  stack = true, close = true },
    ['weed']       = { label = 'Weed',          weight = 300,  stack = true, close = true },
    ['bouteille']  = { label = 'Water bottle',  weight = 600,  stack = true, close = true, description = 'Water a plant' },
}
