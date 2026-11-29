-- ox_inventory : à copier dans ox_inventory/data/items.lua (copy into ox_inventory/data/items.lua)
-- Images : install/images/<nom>.webp vers ox_inventory/web/images/
return {
    ['pneu'] = { label = 'Tyre', weight = 8000, stack = true, close = true },
    ['pieces_carrosserie'] = { label = 'Body parts', weight = 5000, stack = true, close = true },
    ['pieces_moteur'] = { label = 'Engine parts', weight = 4000, stack = true, close = true },
    ['pieces_transmission'] = { label = 'Transmission parts', weight = 3500, stack = true, close = true },
    ['freins'] = { label = 'Brakes', weight = 3000, stack = true, close = true },
    ['pcb'] = { label = 'Circuit board', weight = 200, stack = true, close = true },
    ['batterie'] = { label = 'Car battery', weight = 5000, stack = true, close = true },
    ['bouteille'] = { label = 'Bottle', weight = 600, stack = true, close = true },
    ['plaque'] = { label = 'Metal plate', weight = 500, stack = true, close = true },
}
